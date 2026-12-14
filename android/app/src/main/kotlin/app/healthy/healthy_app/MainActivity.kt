package app.healthy.healthy_app

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/** Liga o app aos avisos de remédio ([MedicationAlarms]) e aos demais ([CareAlarms]). */
class MainActivity : FlutterActivity() {
    private var medication: MethodChannel? = null
    private var care: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        val medication = MethodChannel(messenger, "healthy/medication_alarms")
        medication.setMethodCallHandler(::handleMedication)
        this.medication = medication
        MedicationAlarms.onChange = { runOnUiThread { medication.invokeMethod("changed", null) } }

        val care = MethodChannel(messenger, "healthy/care_alarms")
        care.setMethodCallHandler(::handleCare)
        this.care = care
        CareAlarms.onChange = { runOnUiThread { care.invokeMethod("changed", null) } }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        MedicationAlarms.onChange = null
        CareAlarms.onChange = null
        medication = null
        care = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val channel = when (intent.action) {
            MedicationAlarms.ACTION_OPEN -> medication
            CareAlarms.ACTION_OPEN -> care
            else -> return
        }
        setIntent(intent)
        channel?.invokeMethod("opened", null)
    }

    /** O intent de um aviso tocado agora, não um reaberto pelo histórico. */
    private fun openedBy(action: String): Intent? {
        val intent = intent ?: return null
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        return intent.takeIf { it.action == action && !fromHistory }
    }

    /** O aviso de remédio em que a pessoa tocou; só na primeira leitura. */
    private fun takeMedication(): Map<String, String?>? {
        val intent = openedBy(MedicationAlarms.ACTION_OPEN) ?: return null
        val medicationId = intent.getStringExtra(MedicationAlarms.EXTRA_MEDICATION) ?: return null
        val opened = mapOf(
            MedicationAlarms.EXTRA_MEDICATION to medicationId,
            MedicationAlarms.EXTRA_SLOT to intent.getStringExtra(MedicationAlarms.EXTRA_SLOT),
            MedicationAlarms.EXTRA_TITLE to intent.getStringExtra(MedicationAlarms.EXTRA_TITLE),
        )
        intent.removeExtra(MedicationAlarms.EXTRA_MEDICATION)
        return opened
    }

    /** Para onde o aviso tocado leva (`tela|ação`); só na primeira leitura. */
    private fun takeCare(): String? {
        val intent = openedBy(CareAlarms.ACTION_OPEN) ?: return null
        val open = intent.getStringExtra(CareAlarms.EXTRA_OPEN) ?: return null
        val value = intent.getStringExtra(CareAlarms.EXTRA_VALUE).orEmpty()
        intent.removeExtra(CareAlarms.EXTRA_OPEN)
        return "$open|$value"
    }

    private fun handleMedication(call: MethodCall, result: MethodChannel.Result) {
        val context = applicationContext
        when (call.method) {
            "sync" -> MedicationAlarms.sync(context, call.arguments as String)
            "clear" -> MedicationAlarms.clear(context)
            "act" -> MedicationAlarms.act(
                context,
                call.argument<String>("medicationId")!!,
                call.argument<String>("slot")!!,
                call.argument<String>("action")!!,
            )
            "answered" -> MedicationAlarms.answered(
                context,
                call.argument<String>("medicationId")!!,
                call.argument<String>("slot")!!,
            )
            "replies" -> return result.success(MedicationAlarms.replies(context))
            "acknowledge" -> MedicationAlarms.acknowledge(context, strings(call))
            "takeOpened" -> return result.success(takeMedication())
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    private fun handleCare(call: MethodCall, result: MethodChannel.Result) {
        val context = applicationContext
        when (call.method) {
            "sync" -> CareAlarms.sync(context, call.arguments as String)
            "clear" -> CareAlarms.clear(context)
            "replies" -> return result.success(CareAlarms.replies(context))
            "acknowledge" -> CareAlarms.acknowledge(context, strings(call))
            "takeOpened" -> return result.success(takeCare())
            else -> return result.notImplemented()
        }
        result.success(null)
    }

    private fun strings(call: MethodCall) =
        (call.arguments as List<*>).filterIsInstance<String>()
}
