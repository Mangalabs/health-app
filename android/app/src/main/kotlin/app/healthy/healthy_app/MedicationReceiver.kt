package app.healthy.healthy_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Alarme do próximo toque, botões dos avisos e os momentos em que o Android
 * apaga ou desloca a agenda (reiniciar, atualizar, mudar a hora).
 */
class MedicationReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val medicationId = intent.getStringExtra(MedicationAlarms.EXTRA_MEDICATION)
        val slot = intent.getStringExtra(MedicationAlarms.EXTRA_SLOT)

        fun act(action: String) {
            if (medicationId != null && slot != null) {
                MedicationAlarms.act(context, medicationId, slot, action)
            }
        }

        when (intent.action) {
            MedicationAlarms.ACTION_TAKEN -> act("taken")
            MedicationAlarms.ACTION_SKIPPED -> act("skipped")
            MedicationAlarms.ACTION_SNOOZE -> act("snooze")
            MedicationAlarms.ACTION_DISMISS_STOCK ->
                if (medicationId != null) MedicationAlarms.dismissStock(context, medicationId)
            else -> MedicationAlarms.ring(context)
        }
    }
}
