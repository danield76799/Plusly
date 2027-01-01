package com.danield.plusly.app

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.provider.ContactsContract
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Leest de contacten uit het telefoonboek van Android, slaat een gedeeld
 * contact op, en kan een directe WhatsApp-spraakoproep starten wanneer het
 * nummer in de Android-contacten staat.
 *
 * De Flutter-kant vraagt de toestemming (READ_CONTACTS en
 * WRITE_CONTACTS) via permission_handler en roept daarna `listContacts`
 * of `saveContact` aan.
 */
class ContactsChannel(private val context: Context) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "com.danield.plusly.app/contacts"
        private const val WHATSAPP_VOIP_MIME = "vnd.android.cursor.item/vnd.com.whatsapp.voip.call"
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "listContacts" -> {
                try {
                    result.success(listContacts())
                } catch (e: Exception) {
                    result.error("contacts_failed", e.message, null)
                }
            }
            "saveContact" -> {
                try {
                    result.success(saveContact(call))
                } catch (e: Exception) {
                    result.error("contact_save_failed", e.message, null)
                }
            }
            "startWhatsAppCall" -> {
                val phone = call.argument<String>("phone").orEmpty()
                result.success(startWhatsAppCall(phone))
            }
            else -> result.notImplemented()
        }
    }

    /**
     * Probeert rechtstreeks een WhatsApp-spraakoproep te starten via de
     * WhatsApp-VoIP-entry in Android Contacten. Geeft false terug als het
     * nummer niet in de contacten staat of READ_CONTACTS ontbreekt, zodat
     * Flutter kan terugvallen op `https://wa.me/...`.
     */
    private fun startWhatsAppCall(phone: String): Boolean {
        val targetDigits = phone.filter { it.isDigit() }
        if (targetDigits.length < 7) return false
        if (ContextCompat.checkSelfPermission(context, Manifest.permission.READ_CONTACTS)
            != PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }

        val targetTail = if (targetDigits.length >= 9) targetDigits.takeLast(9) else targetDigits
        var matchedDataId: Long? = null

        try {
            context.contentResolver.query(
                ContactsContract.Data.CONTENT_URI,
                arrayOf(
                    ContactsContract.Data._ID,
                    ContactsContract.Data.DATA1,
                ),
                "${ContactsContract.Data.MIMETYPE} = ?",
                arrayOf(WHATSAPP_VOIP_MIME),
                null
            )?.use { cursor ->
                val idIdx = cursor.getColumnIndex(ContactsContract.Data._ID)
                val data1Idx = cursor.getColumnIndex(ContactsContract.Data.DATA1)
                while (cursor.moveToNext()) {
                    val raw = cursor.getString(data1Idx) ?: continue
                    val entryDigits = raw.substringBefore('@').filter { it.isDigit() }
                    if (entryDigits.isEmpty()) continue
                    if (entryDigits == targetDigits ||
                        (entryDigits.length >= 9 && entryDigits.takeLast(9) == targetTail)
                    ) {
                        matchedDataId = cursor.getLong(idIdx)
                        break
                    }
                }
            }
        } catch (_: Throwable) {
            return false
        }

        val dataId = matchedDataId ?: return false
        val dataUri = ContentUris.withAppendedId(ContactsContract.Data.CONTENT_URI, dataId)
        for (pkg in listOf("com.whatsapp", "com.whatsapp.w4b", null)) {
            try {
                val intent = Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(dataUri, WHATSAPP_VOIP_MIME)
                    if (pkg != null) setPackage(pkg)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(intent)
                return true
            } catch (_: Throwable) {
                // Probeer volgende WhatsApp-variant of val terug op wa.me.
            }
        }
        return false
    }

    /**
     * Leest de contacten met een telefoonnummer uit het telefoonboek.
     *
     * Een contact zonder nummer is niet bruikbaar om te delen, dus die
     * worden overgeslagen.
     */
    private fun listContacts(): List<Map<String, Any?>> {
        val contacten = linkedMapOf<String, MutableMap<String, Any?>>()

        // Eerst de telefoonnummers.
        val telefoonUri = ContactsContract.CommonDataKinds.Phone.CONTENT_URI
        val telefoonProjectie = arrayOf(
            ContactsContract.CommonDataKinds.Phone.CONTACT_ID,
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME_PRIMARY,
            ContactsContract.CommonDataKinds.Phone.NUMBER
        )
        context.contentResolver.query(
            telefoonUri,
            telefoonProjectie,
            null,
            null,
            "${ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME_PRIMARY} ASC"
        )?.use { cursor ->
            val idIndex = cursor.getColumnIndex(ContactsContract.CommonDataKinds.Phone.CONTACT_ID)
            val nameIndex = cursor.getColumnIndex(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME_PRIMARY)
            val numberIndex = cursor.getColumnIndex(ContactsContract.CommonDataKinds.Phone.NUMBER)
            while (cursor.moveToNext()) {
                val id = cursor.getString(idIndex) ?: continue
                val naam = cursor.getString(nameIndex)?.trim().orEmpty()
                val nummer = cursor.getString(numberIndex)?.trim().orEmpty()
                if (naam.isEmpty() || nummer.isEmpty()) continue
                val contact = contacten.getOrPut(id) {
                    mutableMapOf<String, Any?>(
                        "id" to id,
                        "name" to naam,
                        "phones" to mutableListOf<String>()
                    )
                }
                @Suppress("UNCHECKED_CAST")
                (contact["phones"] as MutableList<String>).add(nummer)
            }
        }

        // Daarna de e-mailadressen, aan dezelfde contacten toevoegen.
        val emailUri = ContactsContract.CommonDataKinds.Email.CONTENT_URI
        val emailProjection = arrayOf(
            ContactsContract.CommonDataKinds.Email.CONTACT_ID,
            ContactsContract.CommonDataKinds.Email.ADDRESS
        )
        context.contentResolver.query(
            emailUri,
            emailProjection,
            null,
            null,
            null
        )?.use { cursor ->
            val idIndex = cursor.getColumnIndex(ContactsContract.CommonDataKinds.Email.CONTACT_ID)
            val addressIndex = cursor.getColumnIndex(ContactsContract.CommonDataKinds.Email.ADDRESS)
            while (cursor.moveToNext()) {
                val id = cursor.getString(idIndex) ?: continue
                val adres = cursor.getString(addressIndex)?.trim().orEmpty()
                if (adres.isEmpty()) continue
                val contact = contacten[id] ?: continue
                if (!contact.containsKey("emails")) {
                    contact["emails"] = mutableListOf<String>()
                }
                @Suppress("UNCHECKED_CAST")
                (contact["emails"] as MutableList<String>).add(adres)
            }
        }

        return contacten.values.toList()
    }

    /**
     * Bewaart een contact in het telefoonboek.
     *
     * De gegevens komen binnen als een map met display_name, phone en
     * email. De vCard hoeft niet apart te worden opgeslagen: de losse
     * velden zijn genoeg voor een bruikbaar contact.
     */
    private fun saveContact(call: MethodCall): Boolean {
        val naam = (call.argument<String>("display_name") ?: "").trim()
        if (naam.isEmpty()) {
            return false
        }
        val telefoons = call.argument<List<String>>("phone") ?: emptyList()
        val emails = call.argument<List<String>>("email") ?: emptyList()

        // Alles in één atomaire batch: een fout laat geen half contact achter.
        val ops = ArrayList<android.content.ContentProviderOperation>()
        ops.add(
            android.content.ContentProviderOperation.newInsert(ContactsContract.RawContacts.CONTENT_URI)
                .withValue(ContactsContract.RawContacts.ACCOUNT_TYPE, null)
                .withValue(ContactsContract.RawContacts.ACCOUNT_NAME, null)
                .build()
        )
        fun dataOp(mime: String, vararg values: Pair<String, Any>) {
            val b = android.content.ContentProviderOperation.newInsert(ContactsContract.Data.CONTENT_URI)
                .withValueBackReference(ContactsContract.Data.RAW_CONTACT_ID, 0)
                .withValue(ContactsContract.Data.MIMETYPE, mime)
            for ((k, v) in values) b.withValue(k, v)
            ops.add(b.build())
        }
        dataOp(
            ContactsContract.CommonDataKinds.StructuredName.CONTENT_ITEM_TYPE,
            ContactsContract.CommonDataKinds.StructuredName.DISPLAY_NAME to naam
        )
        for (telefoon in telefoons.map { it.trim() }.filter { it.isNotEmpty() }) {
            dataOp(
                ContactsContract.CommonDataKinds.Phone.CONTENT_ITEM_TYPE,
                ContactsContract.CommonDataKinds.Phone.NUMBER to telefoon,
                ContactsContract.CommonDataKinds.Phone.TYPE to
                    ContactsContract.CommonDataKinds.Phone.TYPE_MOBILE
            )
        }
        for (email in emails.map { it.trim() }.filter { it.isNotEmpty() }) {
            dataOp(
                ContactsContract.CommonDataKinds.Email.CONTENT_ITEM_TYPE,
                ContactsContract.CommonDataKinds.Email.ADDRESS to email,
                ContactsContract.CommonDataKinds.Email.TYPE to
                    ContactsContract.CommonDataKinds.Email.TYPE_HOME
            )
        }
        return try {
            context.contentResolver.applyBatch(ContactsContract.AUTHORITY, ops)
            true
        } catch (_: Exception) {
            false
        }
    }
}
