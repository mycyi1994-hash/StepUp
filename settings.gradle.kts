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
// 갤럭시 워치(Wear OS 3 이상 — 워치4부터) 앱. 폰 앱과 applicationId · 서명이 같아야 서로 이어진다(2026-12-09)
include(":wear")
