package land.nowt.store

import androidx.fragment.app.FragmentActivity
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result

class NowtStorePlugin :
    FlutterPlugin,
    ActivityAware,
    MethodCallHandler {
    private lateinit var channel: MethodChannel
    private lateinit var seedStore: KeystoreSeedStore

    // BiometricPrompt can only be shown from a FragmentActivity.
    private var activity: FragmentActivity? = null

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        seedStore = KeystoreSeedStore(flutterPluginBinding.applicationContext)
        channel = MethodChannel(flutterPluginBinding.binaryMessenger, "nowt_store")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity as? FragmentActivity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    override fun onMethodCall(
        call: MethodCall,
        result: Result,
    ) {
        when (call.method) {
            "hasStoredSeed" -> {
                result.success(seedStore.hasStoredSeed())
            }

            "storeSeed" -> {
                val seed = call.argument<ByteArray>("seed") ?: return result.missingArgument("seed")
                val promptReason =
                    call.argument<String>("promptReason") ?: return result.missingArgument("promptReason")
                val activity = activity ?: return result.fragmentActivityMissing()
                seedStore.storeSeed(seed, promptReason, activity) { error ->
                    if (error == null) result.success(null) else result.seedStoreError(error)
                }
            }

            "readSeed" -> {
                val promptReason =
                    call.argument<String>("promptReason") ?: return result.missingArgument("promptReason")
                val activity = activity ?: return result.fragmentActivityMissing()
                // The codec copies the seed inside success(), so the store
                // can zero its own copy as soon as this returns.
                seedStore.readSeed(promptReason, activity, result::success, result::seedStoreError)
            }

            "wipeSeed" -> {
                try {
                    seedStore.wipeSeed()
                    result.success(null)
                } catch (exception: Exception) {
                    result.seedStoreError(seedStoreErrorFor(exception))
                }
            }

            else -> {
                result.notImplemented()
            }
        }
    }
}

private fun Result.seedStoreError(error: SeedStoreError) = error(error.code, null, null)

private fun Result.missingArgument(argumentName: String) = error("invalidArgument", "missing $argumentName", null)

private fun Result.fragmentActivityMissing() =
    error(
        SeedStoreError.BIOMETRIC_UNAVAILABLE.code,
        "the host activity must extend FlutterFragmentActivity",
        null,
    )
