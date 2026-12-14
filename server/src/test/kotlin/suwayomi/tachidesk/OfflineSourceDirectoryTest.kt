package suwayomi.tachidesk

import suwayomi.tachidesk.manga.impl.util.findOfflineSourceDirectory
import kotlin.io.path.createTempDirectory
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull

class OfflineSourceDirectoryTest {
    @Test
    fun resolvesOnlyTheOriginalSourceWhenAnExtensionIsMissing() {
        val root = createTempDirectory().toFile()
        val id = 5621901596522308538L
        try {
            root.resolve("Other (ES)/Series").mkdirs()
            root.resolve("LeerCapitulo (EN)/Series").mkdirs()
            assertNull(findOfflineSourceDirectory(root, "Series", id))
            root.resolve("LeerCapitulo (ES)/Series").mkdirs()
            assertEquals("LeerCapitulo (ES)", findOfflineSourceDirectory(root, "Series", id))
            root.resolve("$id/Series").mkdirs()
            assertEquals(id.toString(), findOfflineSourceDirectory(root, "Series", id))
        } finally {
            root.deleteRecursively()
        }
    }
}
