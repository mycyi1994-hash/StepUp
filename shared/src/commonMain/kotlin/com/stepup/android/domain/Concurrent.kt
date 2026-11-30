@file:OptIn(kotlin.concurrent.atomics.ExperimentalAtomicApi::class)

package com.stepup.android.domain

import kotlin.concurrent.atomics.AtomicInt
import kotlin.concurrent.atomics.AtomicReference

/**
 * 여러 일꾼이 함께 쓰는 표 · 수(java.util.concurrent 의 ConcurrentHashMap · AtomicInteger 자리, 2026-11-03 iOS C5).
 * 원자 참조의 바꿔 쓰기로 한 번에 하나 — compute 의 함수는 다시 불릴 수 있으니 부작용 없이 쓴다(ConcurrentHashMap 도 같은 약속).
 */
class ConcurrentMap<K, V> {
    private val ref = AtomicReference(emptyMap<K, V>())

    private inline fun update(change: (Map<K, V>) -> Map<K, V>): Pair<Map<K, V>, Map<K, V>> {
        while (true) {
            val old = ref.load()
            val new = change(old)
            if (ref.compareAndSet(old, new)) return old to new
        }
    }

    operator fun get(key: K): V? = ref.load()[key]
    operator fun set(key: K, value: V) { update { it + (key to value) } }
    fun put(key: K, value: V): V? = update { it + (key to value) }.first[key]
    fun putIfAbsent(key: K, value: V): V? = update { if (key in it) it else it + (key to value) }.first[key]
    fun containsKey(key: K): Boolean = key in ref.load()
    fun remove(key: K): V? = update { it - key }.first[key]

    /** 지금 값이 [value] 일 때만 지운다 — 지웠으면 true */
    fun remove(key: K, value: V): Boolean {
        var removed = false
        update { m -> removed = m[key] == value && key in m; if (removed) m - key else m }
        return removed
    }

    fun compute(key: K, f: (K, V?) -> V?): V? {
        var out: V? = null
        update { m -> out = f(key, m[key]); val v = out; if (v == null) m - key else m + (key to v) }
        return out
    }

    fun computeIfAbsent(key: K, f: (K) -> V): V {
        ref.load()[key]?.let { return it }
        var out: V? = null
        update { m -> val have = m[key]; if (have != null) { out = have; m } else { val v = f(key); out = v; m + (key to v) } }
        @Suppress("UNCHECKED_CAST")
        return out as V
    }

    /** MutableMap.getOrPut 자리(ConcurrentHashMap 에서 쓰던 이름) — 없으면 한 번만 넣는다 */
    fun getOrPut(key: K, f: () -> V): V = computeIfAbsent(key) { f() }

    val keys: Set<K> get() = ref.load().keys
    val values: Collection<V> get() = ref.load().values
    val entries: Set<Map.Entry<K, V>> get() = ref.load().entries
    val size: Int get() = ref.load().size
    fun isEmpty(): Boolean = ref.load().isEmpty()
    fun clear() { ref.store(emptyMap()) }
    fun snapshot(): Map<K, V> = ref.load()
    fun removeIf(predicate: (Map.Entry<K, V>) -> Boolean) { update { m -> m.filterNot(predicate) } }
}

/** AtomicInteger 자리 */
class AtomicCounter(initial: Int = 0) {
    private val v = AtomicInt(initial)
    fun get(): Int = v.load()
    fun set(value: Int) = v.store(value)
    fun incrementAndGet(): Int = v.addAndFetch(1)
    fun decrementAndGet(): Int = v.addAndFetch(-1)
    fun getAndIncrement(): Int = v.fetchAndAdd(1)
    fun addAndGet(delta: Int): Int = v.addAndFetch(delta)
    fun compareAndSet(expect: Int, update: Int): Boolean = v.compareAndSet(expect, update)
}

/** 여러 일꾼이 함께 쓰는 글자 모음(ConcurrentHashMap.newKeySet() 자리) — 넣었으면 true */
class ConcurrentSet<T> {
    private val ref = AtomicReference(emptySet<T>())
    fun add(value: T): Boolean {
        while (true) {
            val now = ref.load()
            if (value in now) return false
            if (ref.compareAndSet(now, now + value)) return true
        }
    }
    fun remove(value: T): Boolean {
        while (true) {
            val now = ref.load()
            if (value !in now) return false
            if (ref.compareAndSet(now, now - value)) return true
        }
    }
    operator fun contains(value: T): Boolean = value in ref.load()
    operator fun plusAssign(value: T) { add(value) }
    operator fun minusAssign(value: T) { remove(value) }
    fun clear() { ref.store(emptySet()) }
    fun snapshot(): Set<T> = ref.load()
    val size: Int get() = ref.load().size
}

/** UUID.randomUUID().toString() 자리(같은 꼴 — 소문자 8-4-4-4-12) */
@OptIn(kotlin.uuid.ExperimentalUuidApi::class)
fun randomUuid(): String = kotlin.uuid.Uuid.random().toString()

/**
 * 바이트로 재는 최근 사용 사본(android.util.LruCache 자리) — 넘치면 가장 오래 안 쓴 것부터 버린다. 한 번에 하나(원자 참조).
 */
class ByteLruCache<K, V>(private val budget: Int, private val sizeOf: (V) -> Int) {
    private val ref = AtomicReference(LinkedHashMap<K, V>())

    private inline fun <R> edit(change: (LinkedHashMap<K, V>) -> R): R {
        while (true) {
            val old = ref.load()
            val copy = LinkedHashMap(old)
            val out = change(copy)
            if (ref.compareAndSet(old, copy)) return out
        }
    }

    fun get(key: K): V? = edit { m -> m.remove(key)?.also { m[key] = it } }

    fun put(key: K, value: V) = edit { m ->
        m.remove(key)
        m[key] = value
        var total = m.values.sumOf(sizeOf)
        val it = m.entries.iterator()
        while (total > budget && m.size > 1 && it.hasNext()) {
            val e = it.next()
            if (e.key == key) continue
            total -= sizeOf(e.value)
            it.remove()
        }
    }

    fun remove(key: K): V? = edit { m -> m.remove(key) }
    fun evictAll() { ref.store(LinkedHashMap()) }
}

/**
 * 아주 짧은 일을 한 번에 하나씩(java 의 synchronized 자리 — 공용 코드). 기다리는 쪽은 돌며 기다리므로 안에서 기다리거나 오래 걸리는 일을 하지 않는다.
 * **다시 들어갈 수 없다** — synchronized 와 달리 쥔 채로 같은 자물쇠를 또 잡으면 그 스레드가 영영 돈다(2026-11-30 크루 러닝 끝냄에서 걸렸다).
 */
class SpinLock {
    @PublishedApi internal val busy = AtomicInt(0)

    inline fun <T> withLock(block: () -> T): T {
        while (!busy.compareAndSet(0, 1)) { /* 다른 쪽이 곧 끝낸다 */ }
        try {
            return block()
        } finally {
            busy.store(0)
        }
    }
}
