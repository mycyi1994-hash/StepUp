// 갤럭시 워치(Wear OS 3 이상 — 갤럭시 워치4부터) 앱 — 2026-12-09 사용자 "갤럭시 워치 앱으로 만들어봐".
// 폰 앱의 지금 러닝(시간 · 거리 · 페이스 · 걸음)을 보이고 일시정지 · 다시 달리기 · 정지를 보낸다. 기록 · 보상은 모두 폰이 한다.
// 폰과 이어지려면 applicationId 와 서명이 폰 앱과 같아야 한다 — debug 는 폰 debug 와 같은 저장소 키(app/debug.keystore).
plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
}

fun secret(env: String, prop: String): String? =
    (System.getenv(env) ?: project.findProperty(prop) as String?)?.trim()?.takeIf { it.isNotEmpty() }

val releaseStorePath = secret("RELEASE_KEYSTORE_PATH", "stepupReleaseKeystorePath")
val releaseStorePassword = secret("RELEASE_KEYSTORE_PASSWORD", "stepupReleaseKeystorePassword")
val releaseKeyAlias = secret("RELEASE_KEY_ALIAS", "stepupReleaseKeyAlias")
val releaseKeyPassword = secret("RELEASE_KEY_PASSWORD", "stepupReleaseKeyPassword")
val releaseSigningReady = releaseStorePath != null && releaseStorePassword != null &&
    releaseKeyAlias != null && releaseKeyPassword != null && rootProject.file(releaseStorePath).exists()

android {
    namespace = "com.stepup.wear"
    compileSdk = 36

    defaultConfig {
        // 폰 앱과 같아야 한다(워치 연결은 같은 앱끼리만)
        applicationId = "com.stepup.android"
        minSdk = 30
        targetSdk = 36
        // 같은 스토어 항목에 폰 · 워치 판이 함께 있다 — 번호가 폰 판과 겹치지 않게 100000 부터
        versionCode = 100001
        versionName = "1.0.0"
    }

    signingConfigs {
        getByName("debug") {
            storeFile = rootProject.file("app/debug.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
        if (releaseSigningReady) {
            create("release") {
                storeFile = rootProject.file(releaseStorePath!!)
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        debug {
            signingConfig = signingConfigs.getByName("debug")
        }
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
            if (releaseSigningReady) signingConfig = signingConfigs.getByName("release")
        }
    }
    sourceSets {
        // 폰 ↔ 워치 약속 — 폰 앱과 같은 파일
        getByName("main") { java.srcDir("../watchlink/src/main/java") }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
    buildFeatures {
        compose = true
    }
    androidResources {
        localeFilters += listOf("ko", "en", "ja", "zh")
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.activity.compose)
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.wear.compose.material)
    implementation(libs.wear.compose.foundation)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.kotlinx.coroutines.android)
    implementation(libs.play.services.wearable)
    debugImplementation(libs.androidx.compose.ui.tooling)
}
