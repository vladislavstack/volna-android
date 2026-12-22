allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

// Плагины (например, file_picker) могут быть собраны со старым compileSdk,
// а их зависимости требуют >= 36. Форсируем compileSdk = 36 для всех
// android-подпроектов, у которых он ниже. Reflection — чтобы не зависеть
// от версий API AGP в корневом скрипте.
subprojects {
    afterEvaluate {
        val androidExt = extensions.findByName("android") ?: return@afterEvaluate
        try {
            val get = androidExt.javaClass.methods.firstOrNull {
                it.name == "getCompileSdkVersion" && it.parameterTypes.isEmpty()
            }
            val set = androidExt.javaClass.methods.firstOrNull {
                it.name == "setCompileSdkVersion" && it.parameterTypes.size == 1 &&
                    (it.parameterTypes[0] == String::class.java || it.parameterTypes[0] == Int::class.javaPrimitiveType)
            }
            if (get != null && set != null) {
                val current = (get.invoke(androidExt) as? String)
                    ?.removePrefix("android-")
                    ?.toIntOrNull() ?: 0
                if (current in 1..35) {
                    if (set.parameterTypes[0] == String::class.java) {
                        set.invoke(androidExt, "android-36")
                    } else {
                        set.invoke(androidExt, 36)
                    }
                }
            }
        } catch (e: Throwable) {
            // Модуль без android-расширения или новый API AGP — пропускаем.
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}