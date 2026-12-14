"""Run the production Kotlin haptics implementation against recording Android doubles."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

project = Path(__file__).resolve().parent.parent
java = Path(os.environ.get('JAVA_HOME', 'C:/Program Files/Java/jdk-17')) / 'bin/java.exe'
compiler = shutil.which('kotlinc')
home = Path(os.environ.get('KOTLIN_HOME') or (
    Path(compiler).resolve().parent.parent if compiler else
    Path('D:/code/androidstudio/plugins/Kotlin/kotlinc')))
if not (home / 'lib/kotlin-compiler.jar').exists():
    raise SystemExit('Set KOTLIN_HOME to the Kotlin compiler directory.')

activity = (project / 'android/app/src/main/kotlin/com/shiguang/focus/MainActivity.kt').read_text(encoding='utf-8')
imports = [line for line in activity.splitlines() if line.startswith('import android.')]
production = '\n'.join(['package com.shiguang.focus', *imports, activity[activity.index('object Haptics {'):]])
files = {
    'Haptics.kt': production,
    'Log.kt': '''package android.util
object Log { var failures = 0
    fun w(tag:String, message:String, error:Throwable) { failures++ }
}''',
    'Context.kt': '''package android.content
import android.os.*
class Context {
    companion object { const val VIBRATOR_MANAGER_SERVICE="manager"; const val VIBRATOR_SERVICE="legacy" }
    var calls=0
    val legacy=Vibrator()
    val manager=VibratorManager()
    var available=true
    fun getSystemService(key:String):Any? {
        calls++
        if (!available) return null
        return if (key==VIBRATOR_SERVICE) legacy else manager
    }
}''',
    'Android.kt': '''package android.os
object Build { object VERSION { var SDK_INT=35 } }
class VibratorManager { val defaultVibrator=Vibrator() }
data class VibrationAttributes(val usage:Int) {
    companion object { const val USAGE_HARDWARE_FEEDBACK=50 }
    class Builder {
        private var usage=0
        fun setUsage(u:Int)=apply {usage=u}
        fun build()=VibrationAttributes(usage)
    }
}
data class VibrationEffect(val effect:Int, val duration:Long=0, val amplitude:Int=0) {
    companion object {
        const val EFFECT_TICK=1; const val EFFECT_CLICK=2; const val EFFECT_HEAVY_CLICK=3
        fun createPredefined(id:Int)=VibrationEffect(id)
        fun createOneShot(ms:Long, amp:Int)=VibrationEffect(0,ms,amp)
    }
}
class Vibrator {
    var present=true
    var fail=false
    var count=0
    var effect:VibrationEffect?=null
    var attributes:VibrationAttributes?=null
    fun hasVibrator()=present
    fun vibrate(ms:Long) { vibrate(VibrationEffect(0,ms)) }
    fun vibrate(e:VibrationEffect, a:VibrationAttributes?=null) {
        if(fail) throw SecurityException()
        count++; effect=e; attributes=a
    }
}''',
    'Checks.kt': '''package com.shiguang.focus
import android.content.Context
import android.os.*
import android.util.Log
fun main() {
    val ctx=Context()
    Haptics.perform(ctx,null)
    Haptics.perform(ctx,"unknown")
    check(ctx.calls==0)
    for (sdk in listOf(25,26,28,29,30,31,32,33,35)) {
        Build.VERSION.SDK_INT=sdk
        val device=if(sdk>=31) ctx.manager.defaultVibrator else ctx.legacy
        for ((i,kind) in listOf("selection","light","medium").withIndex()) {
            val before=device.count
            Haptics.perform(ctx,kind)
            check(device.count==before+1)
            check(device.effect==when {
                sdk<26 -> VibrationEffect(0,10)
                sdk<29 -> VibrationEffect(0,listOf(8L,12L,18L)[i],listOf(70,110,160)[i])
                else -> VibrationEffect(i+1)
            })
            check(device.attributes==if(sdk>=33) VibrationAttributes(50) else null)
        }
    }
    val v=ctx.manager.defaultVibrator
    val before=v.count
    ctx.available=false
    Haptics.perform(ctx,"light")
    ctx.available=true
    v.present=false
    Haptics.perform(ctx,"light")
    v.present=true
    v.fail=true
    Haptics.perform(ctx,"light")
    check(v.count==before && Log.failures==1)
    println("PASS haptics on 9 SDK levels, unsupported inputs, missing hardware and service failure")
}''',
}

(project / 'build').mkdir(exist_ok=True)
with tempfile.TemporaryDirectory(dir=project / 'build') as folder:
    src = Path(folder)
    for name, content in files.items():
        (src / name).write_text(content, encoding='utf-8')
    classes = src / 'classes'
    subprocess.run([str(java), '-cp', str(home / 'lib/*'),
                    'org.jetbrains.kotlin.cli.jvm.K2JVMCompiler', '-kotlin-home', str(home),
                    '-d', str(classes), *map(str, src.glob('*.kt'))], check=True, timeout=90)
    subprocess.run([str(java), '-cp', os.pathsep.join([str(classes), str(home / 'lib/kotlin-stdlib.jar')]),
                    'com.shiguang.focus.ChecksKt'], check=True, timeout=30)
