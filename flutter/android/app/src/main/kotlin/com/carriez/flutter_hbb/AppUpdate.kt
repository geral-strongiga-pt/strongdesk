package com.carriez.flutter_hbb

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import org.json.JSONObject
import java.io.File
import java.security.MessageDigest

/**
 * StrongDesk: instala as versões que vêm do portal. Quem confirma a assinatura da ficha é o Rust
 * (update_metadata.rs); aqui confere-se o SHA-256 dos bytes entregues ao Android. O Android só aceita um
 * APK com a mesma chave da app instalada, e pede sempre a confirmação ao utilizador.
 */
object AppUpdate {
    private const val TAG = "AppUpdate"
    private const val NOTIFY_ID = 90
    private const val NOTIFY_CHANNEL = "atualizacoes"

    /** Devolve o erro, ou vazio. O resultado da instalação chega depois ao UpdateReceiver. */
    fun install(context: Context, request: String): String {
        return try {
            val json = JSONObject(request)
            start(context, File(json.getString("path")), json.getString("sha256"))
            ""
        } catch (e: Exception) {
            Log.e(TAG, "install failed", e)
            e.message ?: e.toString()
        }
    }

    private fun start(context: Context, apk: File, sha256: String) {
        val packages = context.packageManager
        val new = packages.getPackageArchiveInfo(apk.path, 0)
            ?: throw IllegalStateException("O ficheiro da atualização não é um APK válido.")
        val current = packages.getPackageInfo(context.packageName, 0)
        if (new.packageName != context.packageName || code(new) <= code(current)) {
            throw IllegalStateException("O APK não é uma versão mais recente desta app.")
        }
        val installer = packages.packageInstaller
        // Um pedido anterior a que ninguém respondeu.
        installer.mySessions.forEach { abandon(installer, it.sessionId) }
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(context.packageName)
        params.setSize(apk.length())
        val id = installer.createSession(params)
        try {
            installer.openSession(id).use { session ->
                val digest = MessageDigest.getInstance("SHA-256")
                session.openWrite("base.apk", 0, apk.length()).use { output ->
                    apk.inputStream().use { input ->
                        val buffer = ByteArray(65536)
                        while (true) {
                            val count = input.read(buffer)
                            if (count < 0) break
                            digest.update(buffer, 0, count)
                            output.write(buffer, 0, count)
                        }
                    }
                    session.fsync(output)
                }
                val actual = digest.digest().joinToString("") { "%02x".format(it) }
                if (!actual.equals(sha256, ignoreCase = true)) {
                    throw SecurityException("O APK não corresponde à ficha assinada.")
                }
                // O Android acrescenta o resultado a este Intent, por isso tem de ser mutável.
                val mutable =
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
                val result = PendingIntent.getBroadcast(
                    context, id, Intent(context, UpdateReceiver::class.java),
                    PendingIntent.FLAG_UPDATE_CURRENT or mutable
                )
                session.commit(result.intentSender)
            }
        } catch (e: Exception) {
            abandon(installer, id)
            throw e
        }
    }

    @Suppress("DEPRECATION")
    private fun code(info: PackageInfo): Int = info.versionCode

    private fun abandon(installer: PackageInstaller, id: Int) {
        try {
            installer.abandonSession(id)
        } catch (e: Exception) {
            Log.w(TAG, "abandonSession $id: ${e.message}")
        }
    }

    /** O pedido do Android: abre-se logo se a app estiver à vista; senão fica numa notificação. */
    fun askUser(context: Context, confirm: Intent) {
        confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (MainActivity.isVisible) {
            context.startActivity(confirm)
            return
        }
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(NOTIFY_CHANNEL, "Atualizações", NotificationManager.IMPORTANCE_DEFAULT)
            )
        }
        val immutable =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0
        val open = PendingIntent.getActivity(
            context, NOTIFY_ID, confirm, PendingIntent.FLAG_UPDATE_CURRENT or immutable
        )
        val name = context.applicationInfo.loadLabel(context.packageManager)
        manager.notify(
            NOTIFY_ID,
            NotificationCompat.Builder(context, NOTIFY_CHANNEL)
                .setSmallIcon(R.mipmap.ic_stat_logo)
                .setContentTitle("Nova versão do $name")
                .setContentText("Toque para atualizar.")
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
        )
    }

    fun showError(message: String) {
        MainActivity.flutterMethodChannel?.invokeMethod(
            "msgbox", mapOf(
                "type" to "custom-nook-nocancel-hasclose-error",
                "title" to "Error",
                "text" to message
            )
        )
    }
}

class UpdateReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val status =
            intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        when (status) {
            PackageInstaller.STATUS_PENDING_USER_ACTION ->
                intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
                    ?.let { AppUpdate.askUser(context, it) }
            // O utilizador recusou, ou o pedido foi trocado por outro.
            PackageInstaller.STATUS_SUCCESS, PackageInstaller.STATUS_FAILURE_ABORTED -> {}
            else -> {
                val detail = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
                Log.e("UpdateReceiver", "install failed: $status $detail")
                if (MainActivity.isVisible) {
                    AppUpdate.showError("A atualização não foi instalada. ${detail ?: status}")
                }
            }
        }
    }
}
