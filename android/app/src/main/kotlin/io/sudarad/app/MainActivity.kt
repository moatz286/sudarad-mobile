package io.sudarad.app

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

// local_auth requires a FragmentActivity to show the biometric prompt.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(DicomListenerPlugin(applicationContext))
        flutterEngine.plugins.add(EthernetPlugin(applicationContext))
    }
}
