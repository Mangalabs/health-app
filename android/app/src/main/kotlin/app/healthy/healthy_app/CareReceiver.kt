package app.healthy.healthy_app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Alarme do próximo aviso, botões e os momentos em que o Android apaga ou
 * desloca a agenda (reiniciar, atualizar, mudar a hora).
 */
class CareReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == CareAlarms.ACTION_BUTTON) {
            CareAlarms.button(context, intent)
        } else {
            CareAlarms.ring(context)
        }
    }
}
