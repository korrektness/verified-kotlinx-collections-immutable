import kotlinx.collections.immutable.*
fun main() {
    var bad = 0
    for (n in 0..1100 step 1) for (from in 0..n step (if (n < 140) 1 else 32)) {
        val r = try { List(n) { it }.toPersistentList().removingAll((from until n).toSet()) } catch (e: Exception) { null }
        if (r == null || r.toList() != List(from) { it } || r.adding(7).toList() != List(from) { it } + 7) { bad++; if (bad <= 3) println("wrong: n=$n from=$from -> ${r?.let { "size ${it.size}, last ${it.lastOrNull()}" } ?: "exception"}") }
    }
    println("wrong results: $bad")
}
