package com.technion.scamurai.sms

/**
 * Decides when two spellings are the same phone number.
 *
 * The whole number counts, with its country code. Android's own comparison
 * also accepts numbers that only end the same, so a stranger at
 * +1 650 000 2191 passed as the contact 050 000 2191 and skipped the scam
 * filter (#222). The same rule as `senderKey` and `sameAddress` in Dart.
 *
 * Uses nothing of Android, so it can be tested without a phone.
 */
object PhoneKey {
    /** Numbers with fewer digits than this, such as 1800, are never lookalikes. */
    private const val LOOKALIKE_DIGITS = 7

    /**
     * One spelling for each phone number: 0500002191 for +972 50-000-2191,
     * 00972500002191, 972500002191, 050-000-2191 and 500002191, which was
     * saved without its first 0; 16500002191 for +1 650 000 2191 with or
     * without its plus. Null for a sender name such as "Clinic", which is not
     * a number.
     */
    fun of(address: String): String? {
        if (address.any { it.isLetter() }) return null
        // A saved number can go on after a pause, to dial an extension.
        val number = address.substringBefore(',').substringBefore(';')
        // Digits of any script: a contact can be saved with Arabic ones.
        val digits = number.mapNotNull { it.digitToIntOrNull() }.joinToString("")
        if (digits.isEmpty()) return null
        if (number.any { it == '*' || it == '#' }) {
            return number.filter { it.isDigit() || it == '*' || it == '#' }
        }
        val isInternational = '+' in number || digits.startsWith("00")
        val significant = digits.trimStart('0')
        // Without a + this is only the country code when a whole number
        // follows, so a short local number that begins with 972 is left alone.
        if (significant.startsWith("972") && (isInternational || significant.length >= 11)) {
            return "0" + significant.drop(3).trimStart('0')
        }
        if (isInternational) return significant.ifEmpty { digits }
        // An Israeli mobile number that was saved without its first 0.
        return if (digits.length == 9 && digits.startsWith("5")) "0$digits" else digits
    }

    /** Whether [one] and [other] are the same phone number, however written. */
    fun isSame(one: String, other: String): Boolean {
        val key = of(one) ?: return false
        return key == of(other)
    }

    /**
     * Whether [one] and [other] are different numbers that end the same.
     * Android can put the messages of two such numbers in one conversation.
     */
    fun isLookalike(one: String, other: String): Boolean {
        if (one == other) return false
        val key = of(one) ?: return false
        val otherKey = of(other) ?: return false
        return key != otherKey &&
            key.length >= LOOKALIKE_DIGITS &&
            otherKey.length >= LOOKALIKE_DIGITS &&
            key.takeLast(LOOKALIKE_DIGITS) == otherKey.takeLast(LOOKALIKE_DIGITS)
    }
}
