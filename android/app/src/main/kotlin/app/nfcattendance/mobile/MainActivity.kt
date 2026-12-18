package app.nfcattendance.mobile

import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyPairGenerator
import java.security.KeyStore
import java.security.PrivateKey
import java.security.Signature
import java.security.spec.ECGenParameterSpec

class MainActivity : FlutterActivity() {
    private var licenseChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        licenseChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "nfc_attendance/license_keystore",
        ).also { channel ->
            channel.setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "getIdentity" -> result.success(deviceIdentity())
                        "sign" -> {
                            val message = call.argument<ByteArray>("message")
                            if (message == null) {
                                result.error("invalid_message", "Message is required", null)
                            } else {
                                result.success(sign(message))
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    result.error("license_keystore_error", error.message, null)
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        licenseChannel?.setMethodCallHandler(null)
        licenseChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun deviceIdentity(): Map<String, Any> {
        val keyStore = androidKeyStore()
        val publicKey = if (keyStore.containsAlias(KEY_ALIAS)) {
            (keyStore.getEntry(KEY_ALIAS, null) as? KeyStore.PrivateKeyEntry)
                ?.certificate?.publicKey
                ?: run {
                    keyStore.deleteEntry(KEY_ALIAS)
                    generateDeviceKey()
                }
        } else {
            generateDeviceKey()
        }
        val encoded = publicKey.encoded
        if (encoded.size < 65) {
            throw IllegalStateException("Invalid P-256 public key")
        }
        val rawPublicKey = encoded.copyOfRange(encoded.size - 65, encoded.size)
        val fingerprint = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ANDROID_ID,
        )
        if (fingerprint.isNullOrBlank()) {
            throw IllegalStateException("Android device identifier is unavailable")
        }
        val privateEntry = keyStore.getEntry(KEY_ALIAS, null) as KeyStore.PrivateKeyEntry
        return mapOf(
            "publicKey" to android.util.Base64.encodeToString(
                rawPublicKey,
                android.util.Base64.URL_SAFE or android.util.Base64.NO_WRAP or android.util.Base64.NO_PADDING,
            ),
            "fingerprint" to fingerprint,
            "hardwareBacked" to isHardwareBacked(privateEntry.privateKey),
        )
    }

    private fun generateDeviceKey(): java.security.PublicKey {
        val generator = KeyPairGenerator.getInstance("EC", "AndroidKeyStore")
        val spec = android.security.keystore.KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            android.security.keystore.KeyProperties.PURPOSE_SIGN or
                android.security.keystore.KeyProperties.PURPOSE_VERIFY,
        )
            .setAlgorithmParameterSpec(ECGenParameterSpec("secp256r1"))
            .setDigests(android.security.keystore.KeyProperties.DIGEST_SHA256)
            .setUserAuthenticationRequired(false)
            .build()
        generator.initialize(spec)
        return generator.generateKeyPair().public
    }

    private fun sign(message: ByteArray): ByteArray {
        val keyStore = androidKeyStore()
        val entry = keyStore.getEntry(KEY_ALIAS, null) as? KeyStore.PrivateKeyEntry
            ?: throw IllegalStateException("Device signing key is unavailable")
        val signature = Signature.getInstance("SHA256withECDSA")
        signature.initSign(entry.privateKey)
        signature.update(message)
        return signature.sign()
    }

    @Suppress("DEPRECATION")
    private fun isHardwareBacked(privateKey: PrivateKey): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return false
        val factory = java.security.KeyFactory.getInstance(
            privateKey.algorithm,
            "AndroidKeyStore",
        )
        val keyInfo = factory.getKeySpec(
            privateKey,
            android.security.keystore.KeyInfo::class.java,
        )
        return keyInfo.isInsideSecureHardware
    }

    private fun androidKeyStore(): KeyStore =
        KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

    companion object {
        private const val KEY_ALIAS = "nfc_attendance_device_p256_v1"
    }
}
