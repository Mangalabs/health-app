package app.healthy.healthy_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.UUID

/**
 * Aviso de remédio que insiste: toca no horário e repete de tempos em tempos
 * até a pessoa responder.
 *
 * O app entrega a lista de doses; daqui em diante tudo acontece sem ele. Só há
 * um alarme agendado por vez (o próximo toque), então não há limite de doses.
 */
object MedicationAlarms {
    const val ACTION_RING = "app.healthy.medication.RING"
    const val ACTION_TAKEN = "app.healthy.medication.TAKEN"
    const val ACTION_SKIPPED = "app.healthy.medication.SKIPPED"
    const val ACTION_SNOOZE = "app.healthy.medication.SNOOZE"
    const val ACTION_DISMISS_STOCK = "app.healthy.medication.DISMISS_STOCK"
    const val ACTION_OPEN = "app.healthy.medication.OPEN"

    const val EXTRA_MEDICATION = "medicationId"
    const val EXTRA_SLOT = "slot"
    const val EXTRA_TITLE = "title"

    private const val CHANNEL = "healthy_medication_alarm"
    private const val STOCK_CHANNEL = "healthy_medication_stock"
    private const val LOW_STOCK = 3
    private const val STOCK_HOUR = 10
    private const val STOCK_LAST_HOUR = 21
    private const val MINUTE = 60_000L
    private const val DAY = 24 * 60 * MINUTE

    /** Preenchido enquanto a tela do app está viva. */
    var onChange: (() -> Unit)? = null

    private class Dose(json: JSONObject) {
        val medicationId: String = json.getString("medicationId")
        val slot: String = json.getString("slot")
        val at = parse(slot)
        val stop = parse(json.getString("stopSlot"))
        val title: String = json.getString("title")
        val key = "$medicationId|$slot"
    }

    private class Store(context: Context) {
        private val prefs: SharedPreferences =
            context.getSharedPreferences("medication_alarms", Context.MODE_PRIVATE)

        val plan = JSONObject(prefs.getString("plan", null) ?: "{}")
        val answered = JSONObject(prefs.getString("answered", null) ?: "{}")
        val snoozed = JSONObject(prefs.getString("snoozed", null) ?: "{}")
        val rang = JSONObject(prefs.getString("rang", null) ?: "{}")
        val stockShown = JSONObject(prefs.getString("stockShown", null) ?: "{}")
        var replies = JSONArray(prefs.getString("replies", null) ?: "[]")

        val doses: List<Dose>
            get() = plan.optJSONArray("doses").objects().map { Dose(it) }

        val medications: List<JSONObject>
            get() = plan.optJSONArray("medications").objects()

        val step: Long get() = plan.optLong("intervalMinutes", 15) * MINUTE

        fun save() {
            prefs.edit()
                .putString("plan", plan.toString())
                .putString("answered", answered.toString())
                .putString("snoozed", snoozed.toString())
                .putString("rang", rang.toString())
                .putString("stockShown", stockShown.toString())
                .putString("replies", replies.toString())
                .apply()
        }
    }

    private fun JSONArray?.objects(): List<JSONObject> =
        if (this == null) emptyList() else (0 until length()).map { getJSONObject(it) }

    private fun local(pattern: String) = SimpleDateFormat(pattern, Locale.US)

    private fun parse(slot: String): Long = local("yyyy-MM-dd'T'HH:mm").parse(slot)!!.time

    private fun today(now: Long): String = local("yyyy-MM-dd").format(Date(now))

    // ---------------------------------------------------------------- agenda

    /** Recebe a lista nova do app. */
    fun sync(context: Context, planJson: String) {
        val store = Store(context)
        val now = System.currentTimeMillis()
        val before = store.doses

        val next = JSONObject(planJson)
        store.plan.keys().asSequence().toList().forEach { store.plan.remove(it) }
        next.keys().forEach { store.plan.put(it, next.get(it)) }
        // O que foi tomado pelo aviso e ainda não chegou ao servidor.
        store.replies.objects()
            .filter { it.optString("status") == "TAKEN" }
            .forEach { takeFromStock(store, it.optString("medicationId")) }

        // Tira da barra o que saiu da agenda (respondido, editado ou removido).
        val keys = store.doses.map { it.key }.toSet()
        val medications = store.medications.map { it.optString("id") }.toSet()
        before
            .filter { it.key !in keys && (it.medicationId !in medications || it.stop > now) }
            .forEach { notifications(context).cancel(it.key.hashCode()) }

        prune(store.answered, now - 7 * DAY)
        prune(store.rang, now - 7 * DAY)
        store.save()
        schedule(context)
    }

    fun clear(context: Context) {
        val store = Store(context)
        store.doses.forEach { notifications(context).cancel(it.key.hashCode()) }
        store.medications.forEach { notifications(context).cancel(stockId(it.optString("id"))) }
        listOf(store.plan, store.answered, store.snoozed, store.rang, store.stockShown)
            .forEach { json -> json.keys().asSequence().toList().forEach { json.remove(it) } }
        store.save()
        alarms(context).cancel(ringIntent(context))
    }

    private fun prune(times: JSONObject, limit: Long) {
        times.keys().asSequence().toList()
            .filter { times.optLong(it) < limit }
            .forEach { times.remove(it) }
    }

    /** O último horário de toque da dose que já passou. */
    private fun lastSlot(dose: Dose, now: Long, step: Long) =
        dose.at + (now - dose.at) / step * step

    /** Quando a dose toca de novo; nulo se não toca mais. */
    private fun nextRing(store: Store, dose: Dose, now: Long): Long? {
        if (store.snoozed.has(dose.key)) {
            return maxOf(store.snoozed.getLong(dose.key), now + 1000)
        }
        val time = if (dose.at > now) {
            dose.at
        } else {
            val last = lastSlot(dose, now, store.step)
            val rang = store.rang.optLong(dose.key)
            // O toque deste minuto ainda não saiu: não o pule.
            if (rang < last && now - last < 2 * MINUTE && last < dose.stop) {
                return now + 1000
            }
            last + store.step
        }
        return time.takeIf { it < dose.stop }
    }

    private fun nextStockNotice(store: Store, now: Long): Long? {
        if (store.medications.none { it.optInt("stock") <= LOW_STOCK }) return null
        val time = Calendar.getInstance().apply {
            timeInMillis = now
            set(Calendar.HOUR_OF_DAY, STOCK_HOUR)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        if (time.timeInMillis <= now) time.add(Calendar.DAY_OF_MONTH, 1)
        return time.timeInMillis
    }

    /** Agenda o próximo toque. */
    private fun schedule(context: Context) {
        val store = Store(context)
        val now = System.currentTimeMillis()
        val next = (
            store.doses
                .filter { !store.answered.has(it.key) }
                .mapNotNull { nextRing(store, it, now) } +
                listOfNotNull(nextStockNotice(store, now))
            ).minOrNull()

        val manager = alarms(context)
        val intent = ringIntent(context)
        if (next == null) {
            manager.cancel(intent)
        } else if (Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()) {
            manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, intent)
        } else {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, next, intent)
        }
    }

    // ----------------------------------------------------------------- toque

    /** Mostra o que está na hora e agenda o próximo. */
    fun ring(context: Context) {
        val store = Store(context)
        val now = System.currentTimeMillis() + 1000
        val doses = store.doses

        for (dose in doses) {
            if (store.answered.has(dose.key)) continue
            val snooze = store.snoozed.optLong(dose.key)
            val due = if (snooze > 0) {
                now >= snooze
            } else {
                // Um relógio atrasado à mão não pode calar o aviso.
                val rang = store.rang.optLong(dose.key).takeIf { it <= now } ?: 0
                now >= dose.at && now < dose.stop && rang < lastSlot(dose, now, store.step)
            }
            if (!due) continue

            val again = store.rang.has(dose.key) || now - dose.at >= store.step
            // Chegou a dose nova: o aviso da anterior sai.
            doses.filter { it.medicationId == dose.medicationId && it.at < dose.at }
                .forEach { notifications(context).cancel(it.key.hashCode()) }
            post(context, dose, again)
            store.rang.put(dose.key, now)
            store.snoozed.remove(dose.key)
        }

        ringStock(context, store, now)
        store.save()
        schedule(context)
    }

    private fun ringStock(context: Context, store: Store, now: Long) {
        val hour = Calendar.getInstance().apply { timeInMillis = now }.get(Calendar.HOUR_OF_DAY)
        // Estoque não é urgente: não avisa à noite.
        if (hour < STOCK_HOUR || hour >= STOCK_LAST_HOUR) return
        val day = today(now)
        for (medication in store.medications) {
            val id = medication.optString("id")
            val stock = medication.optInt("stock")
            if (stock > LOW_STOCK || store.stockShown.optString(id) == day) continue
            postStock(context, id, medication.optString("name"), stock)
            store.stockShown.put(id, day)
        }
    }

    /** Algum remédio já avisou ou foi respondido hoje. */
    fun rangToday(context: Context): Boolean {
        val store = Store(context)
        val day = today(System.currentTimeMillis())
        return listOf(store.rang, store.answered).any { times ->
            times.keys().asSequence().any { today(times.optLong(it)) == day }
        }
    }

    // -------------------------------------------------------------- respostas

    /** Botão do aviso (ou da tela da dose). */
    fun act(context: Context, medicationId: String, slot: String, action: String) {
        val store = Store(context)
        val now = System.currentTimeMillis()
        when (action) {
            "taken" -> answer(context, store, medicationId, slot, "TAKEN")
            "skipped" -> answer(context, store, medicationId, slot, "SKIPPED")
            "snooze" -> {
                val key = "$medicationId|$slot"
                store.snoozed.put(key, now + store.step)
                notifications(context).cancel(key.hashCode())
            }
            "skipAllToday" -> {
                val day = today(now)
                val slots = store.doses
                    .filter { it.medicationId == medicationId && it.slot.startsWith(day) }
                    .filter { !store.answered.has(it.key) }
                    .map { it.slot }
                (slots + slot).distinct()
                    .filter { !store.answered.has("$medicationId|$it") }
                    .forEach { answer(context, store, medicationId, it, "SKIPPED") }
            }
        }
        store.save()
        schedule(context)
        onChange?.invoke()
    }

    /** Respondida dentro do app, que já avisou o servidor. */
    fun answered(context: Context, medicationId: String, slot: String) {
        val store = Store(context)
        silence(context, store, "$medicationId|$slot")
        store.save()
        schedule(context)
    }

    private fun silence(context: Context, store: Store, key: String) {
        store.answered.put(key, System.currentTimeMillis())
        store.snoozed.remove(key)
        store.rang.remove(key)
        notifications(context).cancel(key.hashCode())
    }

    private fun answer(
        context: Context,
        store: Store,
        medicationId: String,
        slot: String,
        status: String,
    ) {
        val key = "$medicationId|$slot"
        // Dois toques no mesmo botão contam uma vez.
        if (store.answered.has(key)) {
            notifications(context).cancel(key.hashCode())
            return
        }
        silence(context, store, key)
        val utc = local("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'")
        utc.timeZone = TimeZone.getTimeZone("UTC")
        store.replies.put(
            JSONObject()
                .put("id", UUID.randomUUID().toString())
                .put("medicationId", medicationId)
                .put("slot", slot)
                .put("status", status)
                .put("at", utc.format(Date()))
                .put("owner", store.plan.optString("owner")),
        )
        if (status == "TAKEN") takeFromStock(store, medicationId)
    }

    private fun takeFromStock(store: Store, medicationId: String) {
        store.medications
            .filter { it.optString("id") == medicationId && it.optInt("stock") > 0 }
            .forEach { it.put("stock", it.optInt("stock") - 1) }
    }

    fun replies(context: Context): String = Store(context).replies.toString()

    fun acknowledge(context: Context, ids: List<String>) {
        val store = Store(context)
        val kept = JSONArray()
        store.replies.objects()
            .filter { it.optString("id") !in ids }
            .forEach { kept.put(it) }
        store.replies = kept
        store.save()
    }

    fun dismissStock(context: Context, medicationId: String) {
        notifications(context).cancel(stockId(medicationId))
    }

    // ------------------------------------------------------------ notificação

    private fun notifications(context: Context) =
        context.getSystemService(NotificationManager::class.java)

    private fun alarms(context: Context) = context.getSystemService(AlarmManager::class.java)

    private fun stockId(medicationId: String) = "stock|$medicationId".hashCode()

    private val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

    private fun ringIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, MedicationReceiver::class.java).setAction(ACTION_RING),
        flags,
    )

    private fun button(
        context: Context,
        label: String,
        action: String,
        code: Int,
        medicationId: String,
        slot: String? = null,
    ): Notification.Action {
        val intent = Intent(context, MedicationReceiver::class.java)
            .setAction(action)
            .putExtra(EXTRA_MEDICATION, medicationId)
            .putExtra(EXTRA_SLOT, slot)
        val pending = PendingIntent.getBroadcast(context, code, intent, flags)
        return Notification.Action.Builder(null, label, pending).build()
    }

    private fun openIntent(
        context: Context,
        code: Int,
        medicationId: String,
        slot: String?,
        title: String,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setAction(ACTION_OPEN)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra(EXTRA_MEDICATION, medicationId)
            .putExtra(EXTRA_SLOT, slot)
            .putExtra(EXTRA_TITLE, title)
        return PendingIntent.getActivity(context, code, intent, flags)
    }

    private fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = notifications(context)
        // Canal das versões anteriores, que não tocava como alarme.
        manager.deleteNotificationChannel("healthy_medication")

        val alarm = NotificationChannel(CHANNEL, "Remédios", NotificationManager.IMPORTANCE_HIGH)
        alarm.description = "Aviso no horário de cada remédio, repetido até você responder"
        alarm.enableVibration(true)
        // Volume de alarme: toca mesmo com o celular no silencioso.
        alarm.setSound(
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION),
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
        )
        manager.createNotificationChannel(alarm)

        manager.createNotificationChannel(
            NotificationChannel(
                STOCK_CHANNEL,
                "Remédio acabando",
                NotificationManager.IMPORTANCE_DEFAULT,
            ),
        )
    }

    @Suppress("DEPRECATION")
    private fun builder(context: Context, channel: String): Notification.Builder =
        (
            if (Build.VERSION.SDK_INT >= 26) {
                Notification.Builder(context, channel)
            } else {
                Notification.Builder(context)
                    .setPriority(Notification.PRIORITY_HIGH)
                    .setDefaults(Notification.DEFAULT_ALL)
            }
            ).setSmallIcon(R.drawable.ic_notification)

    private fun post(context: Context, dose: Dose, again: Boolean) {
        ensureChannels(context)
        val id = dose.key.hashCode()
        val time = dose.slot.substringAfter('T')
        fun action(label: String, name: String) =
            button(context, label, name, id, dose.medicationId, dose.slot)

        val notification = builder(context, CHANNEL)
            .setContentTitle(dose.title)
            .setContentText(if (again) "Atrasada desde $time" else "Dose das $time")
            .setContentIntent(openIntent(context, id, dose.medicationId, dose.slot, dose.title))
            .setCategory(Notification.CATEGORY_ALARM)
            .setShowWhen(true)
            .addAction(action("Tomei", ACTION_TAKEN))
            .addAction(action("Em 15 min", ACTION_SNOOZE))
            .addAction(action("Ignorar", ACTION_SKIPPED))
            .build()
        notifications(context).notify(id, notification)
    }

    private fun postStock(context: Context, medicationId: String, name: String, stock: Int) {
        ensureChannels(context)
        val id = stockId(medicationId)
        val open = openIntent(context, id, medicationId, null, name)
        val notification = builder(context, STOCK_CHANNEL)
            .setContentTitle(if (stock == 0) "$name acabou" else "$name está acabando")
            .setContentText(
                when (stock) {
                    0 -> "Atualize o estoque quando repuser."
                    1 -> "Resta 1."
                    else -> "Restam $stock."
                },
            )
            .setContentIntent(open)
            .setAutoCancel(true)
            .addAction(Notification.Action.Builder(null, "Repor", open).build())
            .addAction(button(context, "Amanhã", ACTION_DISMISS_STOCK, id, medicationId))
            .build()
        notifications(context).notify(id, notification)
    }
}
