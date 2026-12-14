package app.healthy.healthy_app

import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.RemoteInput
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.text.NumberFormat
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.UUID

/**
 * Avisos com botões de água, refeições, jejum, treino, peso e pet.
 *
 * O app entrega a lista de avisos; daqui em diante tudo acontece sem ele. Só há
 * um alarme agendado por vez. O que a pessoa registra pelos botões fica guardado
 * até o app mandar ao servidor. O remédio tem as próprias regras, em
 * [MedicationAlarms].
 */
object CareAlarms {
    const val ACTION_RING = "app.healthy.care.RING"
    const val ACTION_BUTTON = "app.healthy.care.BUTTON"
    const val ACTION_OPEN = "app.healthy.care.OPEN"

    const val EXTRA_OPEN = "open"
    const val EXTRA_VALUE = "value"
    private const val EXTRA_KEY = "key"
    private const val EXTRA_BUTTON = "button"
    private const val EXTRA_TEXT = "text"

    private const val CHANNEL = "healthy_care"
    private const val ALERT_CHANNEL = "healthy_fasting_alert"
    private const val TIMER_CHANNEL = "healthy_fasting"
    private const val MAX_WATER_ML = 3000
    private const val MINUTE = 60_000L
    private const val DAY = 24 * 60 * MINUTE
    private const val GAP_DAYS = 3

    /** Preenchido enquanto a tela do app está viva. */
    var onChange: (() -> Unit)? = null

    private class Notice(val json: JSONObject) {
        val key: String = json.getString("key")
        val group: String = json.getString("group")
        val at = parse(json.getString("at"))
        val expire = parse(json.getString("expire"))
        val alert = json.optBoolean("alert")
        val buttons: List<JSONObject> get() = json.optJSONArray("buttons").objects()
    }

    private class Store(context: Context) {
        private val prefs: SharedPreferences =
            context.getSharedPreferences("care_alarms", Context.MODE_PRIVATE)

        var plan = JSONObject(prefs.getString("plan", null) ?: "{}")

        /** Avisos que não tocam mais: já saíram ou já foram respondidos. */
        val done = JSONObject(prefs.getString("done", null) ?: "{}")
        val snoozed = JSONObject(prefs.getString("snoozed", null) ?: "{}")

        /** Grupo → chave do aviso que está na barra. */
        val shown = JSONObject(prefs.getString("shown", null) ?: "{}")
        var water = JSONObject(prefs.getString("water", null) ?: "{}")
        var replies = JSONArray(prefs.getString("replies", null) ?: "[]")

        /** Dia em que saiu algum aviso além do pet. */
        var noticeDay: String = prefs.getString("noticeDay", "") ?: ""

        val notices: List<Notice>
            get() = plan.optJSONArray("notices").objects().map { Notice(it) }

        val goal: Int get() = plan.optInt("waterGoal", 2000)

        fun save() {
            prefs.edit()
                .putString("plan", plan.toString())
                .putString("done", done.toString())
                .putString("snoozed", snoozed.toString())
                .putString("shown", shown.toString())
                .putString("water", water.toString())
                .putString("replies", replies.toString())
                .putString("noticeDay", noticeDay)
                .apply()
        }
    }

    private fun JSONArray?.objects(): List<JSONObject> =
        if (this == null) emptyList() else (0 until length()).map { getJSONObject(it) }

    private fun JSONObject.keyList(): List<String> = keys().asSequence().toList()

    private fun local(pattern: String) = SimpleDateFormat(pattern, Locale.US)

    private fun parse(slot: String): Long = local("yyyy-MM-dd'T'HH:mm").parse(slot)!!.time

    private fun slot(time: Long): String = local("yyyy-MM-dd'T'HH:mm").format(Date(time))

    private fun day(time: Long): String = local("yyyy-MM-dd").format(Date(time))

    private fun hourMinute(time: Long): String = local("HH:mm").format(Date(time))

    private fun calendar(time: Long) = Calendar.getInstance().apply { timeInMillis = time }

    private fun quiet(time: Long): Boolean {
        val hour = calendar(time).get(Calendar.HOUR_OF_DAY)
        return hour >= 22 || hour < 8
    }

    // ---------------------------------------------------------------- agenda

    /** Recebe o plano novo do app. */
    fun sync(context: Context, planJson: String) {
        val store = Store(context)
        val now = System.currentTimeMillis()
        val before = store.notices.map { it.key }.toSet()
        val sameOwner = store.plan.optString("owner") == JSONObject(planJson).optString("owner")
        store.plan = JSONObject(planJson)

        // O que já passou e é novidade não toca: a pessoa acabou de abrir o app.
        store.notices
            .filter { it.at <= now - 90_000 && (it.key !in before || !sameOwner) }
            .forEach { if (!store.done.has(it.key)) store.done.put(it.key, now) }

        // Água do dia: o total do servidor mais o que ainda não foi enviado.
        val water = store.plan.optJSONObject("water") ?: JSONObject()
        store.replies.objects()
            .filter { it.optString("type") == "water" }
            .forEach {
                val at = it.optLong("time")
                val date = day(at)
                if (water.has(date)) {
                    water.put(date, water.optInt(date) + it.optString("value").toInt())
                }
            }
        store.water = water

        // Sai da barra o que não está mais no plano (já feito ou desligado).
        val keys = store.notices.map { it.key }.toSet()
        store.shown.keyList()
            .filter { store.shown.optString(it) !in keys }
            .forEach {
                notifications(context).cancel(id(it))
                store.shown.remove(it)
            }

        prune(store.done, now - 7 * DAY)
        store.snoozed.keyList().filter { it !in keys }.forEach { store.snoozed.remove(it) }
        store.save()
        ongoing(context, store)
        schedule(context)
    }

    fun clear(context: Context) {
        val store = Store(context)
        store.shown.keyList().forEach { notifications(context).cancel(id(it)) }
        notifications(context).cancel(id("timer"))
        store.plan = JSONObject()
        store.water = JSONObject()
        listOf(store.done, store.snoozed, store.shown)
            .forEach { json -> json.keyList().forEach { json.remove(it) } }
        store.save()
        alarms(context).cancel(ringIntent(context))
    }

    private fun prune(times: JSONObject, limit: Long) {
        times.keyList().filter { times.optLong(it) < limit }.forEach { times.remove(it) }
    }

    private fun dueAt(store: Store, notice: Notice): Long =
        if (store.snoozed.has(notice.key)) store.snoozed.getLong(notice.key) else notice.at

    /** Até quando vale: o adiado ganha o mesmo prazo, contado do novo horário. */
    private fun expiresAt(store: Store, notice: Notice): Long =
        dueAt(store, notice) + (notice.expire - notice.at)

    private fun schedule(context: Context) {
        val store = Store(context)
        val now = System.currentTimeMillis()
        val next = store.notices
            .filter { !store.done.has(it.key) && expiresAt(store, it) > now }
            .minOfOrNull { maxOf(dueAt(store, it), now + 1000) }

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
        val due = store.notices.filter { !store.done.has(it.key) && dueAt(store, it) <= now }

        // De cada tipo, só o mais novo; o pet por último.
        due.groupBy { it.group }.values
            .map { group -> group.maxByOrNull { dueAt(store, it) }!! }
            .sortedBy { if (it.group == "pet") 1 else 0 }
            .forEach { notice ->
                if (expiresAt(store, notice) <= now) return@forEach
                if (notice.group == "water" && waterToday(store) >= store.goal) return@forEach
                if (notice.group == "pet") {
                    val today = day(now)
                    if (store.noticeDay == today || MedicationAlarms.rangToday(context)) {
                        return@forEach
                    }
                } else {
                    store.noticeDay = day(now)
                }
                post(context, store, notice)
                store.shown.put(notice.group, notice.key)
            }
        due.forEach {
            store.done.put(it.key, now)
            store.snoozed.remove(it.key)
        }
        store.save()
        ongoing(context, store)
        schedule(context)
    }

    // -------------------------------------------------------------- respostas

    /** Botão de um aviso. */
    fun button(context: Context, intent: Intent) {
        val key = intent.getStringExtra(EXTRA_KEY) ?: return
        val index = intent.getIntExtra(EXTRA_BUTTON, -1)
        val store = Store(context)
        val notice = store.notices.firstOrNull { it.key == key }
        if (notice == null) {
            // O aviso é de um plano antigo: só tira da barra.
            val group = key.substringBefore('|')
            notifications(context).cancel(id(group))
            return
        }
        val button = notice.buttons.getOrNull(index) ?: return
        val now = System.currentTimeMillis()
        val value = button.optString("value")

        when (button.optString("action")) {
            "water" -> water(context, store, notice, value.toInt())
            "waterInput" -> {
                val typed = RemoteInput.getResultsFromIntent(intent)
                    ?.getCharSequence(EXTRA_TEXT)?.toString().orEmpty()
                val ml = typed.filter { it.isDigit() }.toIntOrNull()
                if (ml == null || ml < 1 || ml > MAX_WATER_ML) {
                    post(
                        context, store, notice,
                        "Digite só o número em ml, até $MAX_WATER_ML.",
                    )
                } else {
                    water(context, store, notice, ml)
                }
            }
            "meal", "exercise" -> {
                reply(store, button.optString("action"), value, now)
                if (button.optString("action") == "exercise") {
                    if (value == "true") store.plan.put("lastWorkout", day(now))
                    finishDay(store, notice.group, now)
                }
                dismiss(context, store, notice)
            }
            "fastStart" -> {
                reply(store, "fastStart", value, now)
                startFast(context, store, notice, now)
                finishDay(store, notice.group, now)
                dismiss(context, store, notice)
            }
            "snooze" -> {
                val later = now + (value.toLongOrNull() ?: 30) * MINUTE
                dismiss(context, store, notice)
                // Das 22 h às 8 h só o remédio e o alerta do jejum tocam.
                if (notice.alert || !quiet(later)) {
                    store.done.remove(notice.key)
                    store.snoozed.put(notice.key, later)
                }
            }
            "tomorrow" -> {
                val time = calendar(notice.at)
                val next = calendar(now).apply {
                    add(Calendar.DAY_OF_MONTH, 1)
                    set(Calendar.HOUR_OF_DAY, time.get(Calendar.HOUR_OF_DAY))
                    set(Calendar.MINUTE, time.get(Calendar.MINUTE))
                    set(Calendar.SECOND, 0)
                }
                dismiss(context, store, notice)
                store.done.remove(notice.key)
                store.snoozed.put(notice.key, next.timeInMillis)
            }
            else -> dismiss(context, store, notice)
        }
        store.save()
        schedule(context)
        onChange?.invoke()
    }

    private fun dismiss(context: Context, store: Store, notice: Notice) {
        notifications(context).cancel(id(notice.group))
        store.shown.remove(notice.group)
        store.done.put(notice.key, System.currentTimeMillis())
    }

    /** Resposta que vale para o dia: os avisos seguintes do tipo não tocam. */
    private fun finishDay(store: Store, group: String, now: Long) {
        val today = day(now)
        store.notices
            .filter { it.group == group && day(it.at) == today }
            .forEach {
                store.done.put(it.key, now)
                store.snoozed.remove(it.key)
            }
    }

    private fun reply(store: Store, type: String, value: String, now: Long) {
        val utc = local("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'")
        utc.timeZone = TimeZone.getTimeZone("UTC")
        store.replies.put(
            JSONObject()
                .put("id", UUID.randomUUID().toString())
                .put("type", type)
                .put("value", value)
                .put("time", now)
                .put("at", utc.format(Date(now)))
                .put("owner", store.plan.optString("owner")),
        )
    }

    private fun waterToday(store: Store) = store.water.optInt(day(System.currentTimeMillis()))

    private fun water(context: Context, store: Store, notice: Notice, ml: Int) {
        val now = System.currentTimeMillis()
        val total = waterToday(store) + ml
        store.water.put(day(now), total)
        reply(store, "water", ml.toString(), now)
        store.done.put(notice.key, now)
        store.shown.remove(notice.group)
        val reached = total >= store.goal
        if (reached) finishDay(store, "water", now)

        // Depois de digitar, o Android exige que o aviso seja atualizado.
        ensureChannels(context)
        val done = builder(context, CHANNEL)
            .setContentTitle(if (reached) "Meta de água cumprida" else "Anotado: $ml ml")
            .setContentText("${number(total)} de ${number(store.goal)} ml hoje.")
            .setContentIntent(openIntent(context, "water", null))
            .setOnlyAlertOnce(true)
            .setAutoCancel(true)
        if (Build.VERSION.SDK_INT >= 26) done.setTimeoutAfter(if (reached) MINUTE else 6000)
        notifications(context).notify(id(notice.group), done.build())
    }

    /** O jejum começado pelo aviso já ganha cronômetro e avisos de meta. */
    private fun startFast(context: Context, store: Store, notice: Notice, now: Long) {
        val start = now - now % MINUTE
        val after = notice.json.optJSONArray("after").objects()
        val notices = store.plan.optJSONArray("notices") ?: JSONArray()
        for (template in after) {
            var at = start + template.getLong("afterMinutes") * MINUTE
            val early = template.optString("earlyTitle")
            var title = template.getString("title")
            if (quiet(at)) {
                val time = calendar(at)
                val hour = time.get(Calendar.HOUR_OF_DAY)
                if (early.isNotEmpty()) {
                    // Antes de dormir, em vez de no meio da noite.
                    if (hour < 8) time.add(Calendar.DAY_OF_MONTH, -1)
                    time.set(Calendar.HOUR_OF_DAY, 22)
                    time.set(Calendar.MINUTE, 0)
                    title = early
                } else {
                    if (hour >= 22) time.add(Calendar.DAY_OF_MONTH, 1)
                    time.set(Calendar.HOUR_OF_DAY, 8)
                    time.set(Calendar.MINUTE, 0)
                }
                at = time.timeInMillis
            }
            val group = template.getString("group")
            notices.put(
                JSONObject(template.toString())
                    .put("key", "$group|${slot(start)}|${notice.buttons[0].optString("value")}")
                    .put("at", slot(at))
                    .put("expire", slot(at + 6 * 60 * MINUTE))
                    .put("title", title),
            )
        }
        store.plan.put("notices", notices)

        val hours = notice.buttons[0].optString("value").toIntOrNull() ?: return
        store.plan.put(
            "fasting",
            JSONObject()
                .put("start", start)
                .put("text", "Meta: $hours h · a partir das ${hourMinute(start + hours * 60 * MINUTE)}"),
        )
        ongoing(context, store)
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

    // ------------------------------------------------------------ notificação

    private fun notifications(context: Context) =
        context.getSystemService(NotificationManager::class.java)

    private fun alarms(context: Context) = context.getSystemService(AlarmManager::class.java)

    private fun id(group: String) = "care|$group".hashCode()

    private val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE

    private fun ringIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, CareReceiver::class.java).setAction(ACTION_RING),
        flags,
    )

    private fun openIntent(context: Context, open: String, value: String?): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .setAction(ACTION_OPEN)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra(EXTRA_OPEN, open)
            .putExtra(EXTRA_VALUE, value)
        // Cada destino tem o próprio código. Um endereço no intent não serve: o
        // Flutter o trataria como um link e procuraria uma tela com esse nome.
        val code = "open|$open|${value.orEmpty()}".hashCode()
        return PendingIntent.getActivity(context, code, intent, flags)
    }

    private fun action(context: Context, notice: Notice, index: Int): Notification.Action {
        val button = notice.buttons[index]
        val label = button.getString("label")
        if (button.optString("action") == "open") {
            val open = openIntent(
                context,
                notice.json.optString("open"),
                button.optString("value"),
            )
            return Notification.Action.Builder(null, label, open).build()
        }

        val typed = button.optString("action") == "waterInput"
        val intent = Intent(context, CareReceiver::class.java)
            .setAction(ACTION_BUTTON)
            // Cada botão precisa de um endereço próprio.
            .setData(Uri.parse("healthy://care/${Uri.encode(notice.key)}/$index"))
            .putExtra(EXTRA_KEY, notice.key)
            .putExtra(EXTRA_BUTTON, index)
        // O campo de digitar precisa que o Android complete o pedido.
        val mutability = when {
            !typed -> PendingIntent.FLAG_IMMUTABLE
            Build.VERSION.SDK_INT >= 31 -> PendingIntent.FLAG_MUTABLE
            else -> 0
        }
        val pending = PendingIntent.getBroadcast(
            context, 0, intent, PendingIntent.FLAG_UPDATE_CURRENT or mutability,
        )
        val action = Notification.Action.Builder(null, label, pending)
        if (typed) {
            action.addRemoteInput(
                RemoteInput.Builder(EXTRA_TEXT).setLabel("Quantos ml?").build(),
            )
        }
        return action.build()
    }

    private fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = notifications(context)
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL,
                "Lembretes do dia",
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply { description = "Água, refeições, treino, peso e pet" },
        )
        manager.createNotificationChannel(
            NotificationChannel(
                ALERT_CHANNEL,
                "Alertas do jejum",
                NotificationManager.IMPORTANCE_HIGH,
            ).apply { description = "Meta alcançada e cuidados em jejuns longos" },
        )
        manager.createNotificationChannel(
            NotificationChannel(
                TIMER_CHANNEL,
                "Cronômetro do jejum",
                NotificationManager.IMPORTANCE_LOW,
            ).apply { description = "Tempo do jejum em andamento" },
        )
    }

    @Suppress("DEPRECATION")
    private fun builder(context: Context, channel: String): Notification.Builder =
        (
            if (Build.VERSION.SDK_INT >= 26) {
                Notification.Builder(context, channel)
            } else {
                Notification.Builder(context)
            }
            ).setSmallIcon(R.drawable.ic_notification)

    private fun number(value: Int): String =
        NumberFormat.getIntegerInstance(Locale("pt", "BR")).format(value)

    /** Dias de calendário desde o último treino; nulo se nunca houve um. */
    private fun daysSinceWorkout(store: Store): Int? {
        val last = store.plan.optString("lastWorkout")
        if (last.isEmpty()) return null
        fun noon(date: String) = parse("${date}T12:00")
        val today = day(System.currentTimeMillis())
        return ((noon(today) - noon(last) + DAY / 2) / DAY).toInt()
    }

    private fun post(context: Context, store: Store, notice: Notice, problem: String? = null) {
        ensureChannels(context)
        val gap = daysSinceWorkout(store)
        val gapText = notice.json.optString("gapText")
        val text = problem
            ?: if (gapText.isNotEmpty() && gap != null && gap >= GAP_DAYS) {
                gapText.replace("{gap}", gap.toString())
            } else {
                notice.json.getString("text").replace("{water}", number(waterToday(store)))
            }
        val builder = builder(context, if (notice.alert) ALERT_CHANNEL else CHANNEL)
            .setContentTitle(notice.json.getString("title"))
            .setContentText(text)
            .setStyle(Notification.BigTextStyle().bigText(text))
            .setContentIntent(openIntent(context, notice.json.optString("open"), null))
            .setShowWhen(true)
            .setAutoCancel(true)
        notice.buttons.indices.take(3).forEach {
            builder.addAction(action(context, notice, it))
        }
        notifications(context).notify(id(notice.group), builder.build())
    }

    /** O cronômetro fixo do jejum em andamento. */
    private fun ongoing(context: Context, store: Store) {
        val fast = store.plan.optJSONObject("fasting")
        if (fast == null) {
            notifications(context).cancel(id("timer"))
            return
        }
        ensureChannels(context)
        val end = Notification.Action.Builder(
            null, "Encerrar", openIntent(context, "fasting", "end"),
        ).build()
        val notification = builder(context, TIMER_CHANNEL)
            .setContentTitle("Jejum em andamento")
            .setContentText(fast.getString("text"))
            .setContentIntent(openIntent(context, "fasting", null))
            // O início vem do servidor. Se o relógio do aparelho estiver um
            // pouco atrás, o cronômetro começa do zero em vez de ficar negativo.
            .setWhen(minOf(fast.getLong("start"), System.currentTimeMillis()))
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_STOPWATCH)
            .addAction(end)
            .build()
        notifications(context).notify(id("timer"), notification)
    }
}
