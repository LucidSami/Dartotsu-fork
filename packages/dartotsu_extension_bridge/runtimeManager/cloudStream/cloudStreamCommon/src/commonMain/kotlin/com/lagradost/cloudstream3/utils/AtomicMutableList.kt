package com.lagradost.cloudstream3.utils

class AtomicMutableList<T>(
    @PublishedApi internal val backing: MutableList<T> = mutableListOf()
) : MutableList<T> {
    inline fun <R> withLock(block: (MutableList<T>) -> R): R = synchronized(this) {
        block(backing)
    }

    override val size: Int
        get() = synchronized(this) { backing.size }

    override fun contains(element: T): Boolean = synchronized(this) { backing.contains(element) }

    override fun containsAll(elements: Collection<T>): Boolean =
        synchronized(this) { backing.containsAll(elements) }

    override fun get(index: Int): T = synchronized(this) { backing[index] }

    override fun indexOf(element: T): Int = synchronized(this) { backing.indexOf(element) }

    override fun isEmpty(): Boolean = synchronized(this) { backing.isEmpty() }

    override fun iterator(): MutableIterator<T> = synchronized(this) { backing.toMutableList().iterator() }

    override fun lastIndexOf(element: T): Int = synchronized(this) { backing.lastIndexOf(element) }

    override fun add(element: T): Boolean = synchronized(this) { backing.add(element) }

    override fun add(index: Int, element: T) = synchronized(this) { backing.add(index, element) }

    override fun addAll(index: Int, elements: Collection<T>): Boolean =
        synchronized(this) { backing.addAll(index, elements) }

    override fun addAll(elements: Collection<T>): Boolean =
        synchronized(this) { backing.addAll(elements) }

    override fun clear() = synchronized(this) { backing.clear() }

    override fun listIterator(): MutableListIterator<T> =
        synchronized(this) { backing.toMutableList().listIterator() }

    override fun listIterator(index: Int): MutableListIterator<T> =
        synchronized(this) { backing.toMutableList().listIterator(index) }

    override fun remove(element: T): Boolean = synchronized(this) { backing.remove(element) }

    override fun removeAll(elements: Collection<T>): Boolean =
        synchronized(this) { backing.removeAll(elements) }

    override fun removeAt(index: Int): T = synchronized(this) { backing.removeAt(index) }

    override fun retainAll(elements: Collection<T>): Boolean =
        synchronized(this) { backing.retainAll(elements) }

    override fun set(index: Int, element: T): T = synchronized(this) { backing.set(index, element) }

    override fun subList(fromIndex: Int, toIndex: Int): MutableList<T> =
        synchronized(this) { backing.subList(fromIndex, toIndex).toMutableList() }
}
