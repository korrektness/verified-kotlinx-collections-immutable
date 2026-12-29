import kotlinx.collections.immutable.implementations.immutableList.MAX_BUFFER_SIZE
import kotlinx.collections.immutable.implementations.immutableList.SmallPersistentVector
import kotlinx.collections.immutable.internal.ListImplementation.checkElementIndex
import kotlinx.collections.immutable.internal.ListImplementation.checkPositionIndex
import kotlinx.collections.immutable.internal.ListImplementation.checkRangeIndexes

// throwsOnlyIf checks when an exception can escape, not its class.
private inline fun expect(call: String, failure: Class<out Exception>?, body: () -> Unit) {
    val actual = try {
        body()
        null
    } catch (e: Exception) {
        e.javaClass
    }
    check(actual == failure) { "$call: expected ${failure?.name ?: "success"}, got ${actual?.name ?: "success"}" }
}

fun main() {
    val bounds = IndexOutOfBoundsException::class.java
    for (size in 0..MAX_BUFFER_SIZE) {
        val buffer = Array<Any?>(size) { if (it == 0) null else Any() }
        val vector = SmallPersistentVector<Any?>(buffer)
        val indices = listOf(Int.MIN_VALUE, -1) + (0..size + 1) + Int.MAX_VALUE
        for (i in indices) {
            val elementError = if (i in buffer.indices) null else bounds
            expect("checkElementIndex($i, $size)", elementError) { checkElementIndex(i, size) }
            expect("get($i) at size $size", elementError) { vector[i] }
            expect("checkPositionIndex($i, $size)", if (i in 0..size) null else bounds) {
                checkPositionIndex(i, size)
            }
            for (end in indices) {
                val rangeError = when {
                    i < 0 || end > size -> bounds
                    i > end -> IllegalArgumentException::class.java
                    else -> null
                }
                expect("checkRangeIndexes($i, $end, $size)", rangeError) { checkRangeIndexes(i, end, size) }
            }
        }
    }
    println("JVM list bounds checks passed for sizes 0..$MAX_BUFFER_SIZE.")
}
