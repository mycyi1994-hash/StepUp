pluginManagement {
    repositories {
        google {
            content {
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
                includeGroupByRegex("androidx.*")
            }
        }
        // Maven Central 이 CI 에서 자주 429(요청이 너무 많음)로 막는다 — 같은 내용의 구글 미러를 먼저 본다
        maven("https://maven-central.storage-download.googleapis.com/maven2/")
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        // Maven Central 이 CI 에서 자주 429(요청이 너무 많음)로 막는다 — 같은 내용의 구글 미러를 먼저 본다
        maven("https://maven-central.storage-download.googleapis.com/maven2/")
        mavenCentral()
    }
}

rootProject.name = "StepUp"
include(":app")
// 안드로이드 · iOS 가 함께 쓰는 규칙(순수 Kotlin)과 iOS 앱 화면(Compose Multiplatform) — docs/ios/README.md
include(":shared")
// 폰 DB(Room KMP) — 안드로이드 · iOS 가 같은 표 · DAO 를 쓴다(2026-11-03 KMP 3단계)
include(":sharedData")
include(":sharedUi")
