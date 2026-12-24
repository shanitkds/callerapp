package com.caller.app.monitoring

import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * The text of the caller card (overlay) and of the caller-ID notification,
 * from the worker's `caller_identified` (ringing) or `caller_details`
 * (answered: full customer details from the server) report.
 */
class CallerCard private constructor(
    val callId: String,
    val callType: String,
    val title: String,
    val lines: List<Line>,
    /** This call's page: add or check the customer's details and notes, see earlier calls. */
    val openRoute: String,
) {
    data class Line(val text: String, val warning: Boolean = false)

    companion object {
        private val DATE = DateTimeFormatter.ofPattern("d MMM yyyy", Locale.ENGLISH)

        fun from(fields: Map<String, Any?>): CallerCard? {
            val callId = fields["callId"] as? String ?: return null
            val callType = if (fields["callType"] == "OUTGOING") "OUTGOING" else "INCOMING"
            val number = (fields["number"] as? String)?.takeIf { it.isNotBlank() }
            @Suppress("UNCHECKED_CAST")
            val customer = fields["customer"] as? Map<String, Any?>
            @Suppress("UNCHECKED_CAST")
            val results = (fields["results"] as? List<Map<String, Any?>>).orEmpty()
            val matches = (fields["matchCount"] as? Number)?.toInt() ?: results.size
            val lines = mutableListOf<Line>()
            val route = "/calls/$callId/complete"

            val title = when (fields["lookupStatus"]) {
                "EXISTING_USER" -> {
                    if (customer != null) {
                        lines += customerLines(customer, number)
                    } else {
                        number?.let { lines += Line(it) }
                    }
                    customer?.get("name") as? String ?: fields["customerName"] as? String ?: "Saved customer"
                }
                "MULTIPLE_MATCHES" -> {
                    number?.let { lines += Line(it) }
                    for (match in results.take(4)) {
                        val name = match["name"] as? String ?: continue
                        val where = (match["location"] as? String)?.takeIf { it.isNotBlank() }
                        lines += Line(if (where != null) "• $name, $where" else "• $name")
                    }
                    "$matches customers on this number"
                }
                else -> {
                    lines += Line(number ?: "Hidden number")
                    if (fields.containsKey("customer") || fields.containsKey("results")) {
                        lines += Line("Not a saved customer. Tap to add their details.")
                    }
                    if (callType == "OUTGOING") "New number" else "New caller"
                }
            }
            return CallerCard(callId, callType, title, lines, route)
        }

        private fun customerLines(c: Map<String, Any?>, fallbackNumber: String?): List<Line> = buildList {
            (text(c["normalized_phone"]) ?: text(c["phone"]) ?: fallbackNumber)?.let { add(Line(it)) }
            listOfNotNull(text(c["pipeline_label"]), text(c["location"])).takeIf { it.isNotEmpty() }
                ?.let { add(Line(it.joinToString(" · "))) }
            text(c["address"])?.let { add(Line(it)) }
            val calls = (c["total_calls"] as? Number)?.toInt()
            val last = date(c["last_call_at"])
            val result = text(c["last_call_result"])?.let(::label)
            if (calls != null) {
                val lastPart = listOfNotNull(last, result).joinToString(", ")
                add(Line(if (lastPart.isEmpty()) "Calls: $calls" else "Calls: $calls · last $lastPart"))
            }
            (c["pending_follow_up_date"] as? String)?.let { raw ->
                val day = parseDay(raw)
                val overdue = day != null && day.isBefore(LocalDate.now())
                add(Line("Follow-up${if (overdue) " overdue" else ""}: ${day?.format(DATE) ?: raw}", warning = overdue))
            }
            date(c["created_at"])?.let { add(Line("Customer since $it")) }
        }

        private fun text(value: Any?) = (value as? String)?.takeIf { it.isNotBlank() }

        private fun parseDay(raw: String): LocalDate? =
            try {
                LocalDate.parse(raw.take(10))
            } catch (e: Exception) {
                null
            }

        private fun date(value: Any?): String? = (value as? String)?.let { parseDay(it)?.format(DATE) }

        /** `FOLLOW_UP_REQUIRED` → "Follow up required". */
        private fun label(code: String) =
            code.lowercase(Locale.ENGLISH).replace('_', ' ').replaceFirstChar { it.titlecase(Locale.ENGLISH) }
    }
}
