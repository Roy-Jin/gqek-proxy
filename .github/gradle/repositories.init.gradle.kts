// Prefers globally reachable mirrors for CI runners.
// The Google-hosted Maven Central mirror avoids both rate limits (HTTP 429)
// and cross-region latency, while the official Gradle Plugin Portal stays in
// the chain because Gradle's own kotlin-dsl plugins are published only there.
// Aliyun mirrors remain as fallbacks and as the primary source for local
// builds, which never load this init script.
// CI copies this file into $GRADLE_USER_HOME/init.d, so it also applies to
// Flutter's included Gradle build.

val pluginRepositories = listOf(
    "https://maven-central.storage-download.googleapis.com/maven2/",
    "https://plugins.gradle.org/m2/",
    "https://dl.google.com/dl/android/maven2/",
    "https://maven.aliyun.com/repository/google",
    "https://maven.aliyun.com/repository/central",
    "https://maven.aliyun.com/repository/gradle-plugin",
    "https://repo.maven.apache.org/maven2/",
)

val dependencyRepositories = listOf(
    "https://maven-central.storage-download.googleapis.com/maven2/",
    "https://dl.google.com/dl/android/maven2/",
    "https://maven.aliyun.com/repository/google",
    "https://maven.aliyun.com/repository/central",
    "https://repo.maven.apache.org/maven2/",
)

beforeSettings {
    fun RepositoryHandler.addMissing(urls: List<String>) {
        val existing = mapNotNullTo(mutableSetOf<String>()) {
            (it as? MavenArtifactRepository)?.url?.toString()?.trimEnd('/')
        }
        urls.forEach { raw ->
            val url = raw.trimEnd('/')
            if (existing.add(url)) {
                maven(url)
            }
        }
    }

    pluginManagement.repositories.addMissing(pluginRepositories)
    dependencyResolutionManagement.repositories.addMissing(dependencyRepositories)
}
