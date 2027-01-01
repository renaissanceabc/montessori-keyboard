plugins { id("org.jetbrains.kotlin.jvm") }

kotlin { compilerOptions { jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17 } }

java {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
}

dependencies {
    testImplementation(kotlin("test-junit"))
    testImplementation("junit:junit:4.13.2")
}

// ParityTest reads the iOS app's tables, so a change there must run it again.
tasks.test { inputs.dir("../../ios/Sources").withPathSensitivity(PathSensitivity.RELATIVE) }
