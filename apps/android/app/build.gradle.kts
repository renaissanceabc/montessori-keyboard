plugins { id("com.android.application") }

android {
    namespace = "com.renaissance.montessorikeyboard"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.renaissance.montessorikeyboard"
        minSdk = 29
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"
    }

    // The iOS app's font files, so there is one copy of each in the repo.
    sourceSets["main"].assets.directories.add("../../ios/Sources/Shared/Fonts")

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    testOptions { unitTests.isIncludeAndroidResources = true }
}

dependencies {
    implementation(project(":core"))
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.18.1")
}
