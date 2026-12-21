package com.example.life_os

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var permission:MethodChannel.Result?=null
    override fun onRequestPermissionsResult(code:Int,names:Array<out String>,results:IntArray){
        super.onRequestPermissionsResult(code,names,results)
        if(code==455){permission?.success(Reminders.allowed(this));permission=null}
    }
    private var backup:MethodChannel.Result?=null
    private var output:ByteArray?=null
    private fun choose(bytes:ByteArray?,result:MethodChannel.Result){
        if(backup!=null){result.error("busy",null,null);return}
        backup=result
        output=bytes
        try{
            startActivityForResult(android.content.Intent(if(bytes==null) android.content.Intent.ACTION_OPEN_DOCUMENT else android.content.Intent.ACTION_CREATE_DOCUMENT).apply {
                type=if(bytes==null)"*/*" else "application/octet-stream"
                addCategory(android.content.Intent.CATEGORY_OPENABLE)
                if(bytes!=null)putExtra(android.content.Intent.EXTRA_TITLE,"LifeOS.lifeos")
            },452)
        }catch(e:Exception){backup=null;output=null;result.error("picker",null,null)}
    }
    private var pending: MethodChannel.Result? = null
    private fun pick(result:MethodChannel.Result) {
        if(pending!=null){result.error("busy",null,null);return}
        pending=result
        try {
            startActivityForResult(android.content.Intent(android.content.Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(android.content.Intent.CATEGORY_OPENABLE)
                type="*/*"
                putExtra(android.content.Intent.EXTRA_MIME_TYPES,arrayOf("image/*","text/*","application/pdf"))
            },451)
        }catch(e:Exception){pending=null;result.error("picker",null,null)}
    }
    override fun onActivityResult(requestCode:Int,resultCode:Int,data:android.content.Intent?){
        if(requestCode==452){
            val reply=backup?:return
            val payload=output
            backup=null
            output=null
            val target=data?.data
            if(resultCode!=RESULT_OK||target==null){reply.success(null);return}
            Thread {
                try{
                    val value:Any=if(payload!=null){
                        contentResolver.openOutputStream(target,"wt")!!.use {it.write(payload)}
                        true
                    }else{
                        val bytes=java.io.ByteArrayOutputStream()
                        contentResolver.openInputStream(target)!!.use { input ->
                            val buf=ByteArray(16384)
                            while(true){
                                val n=input.read(buf)
                                if(n<0)break
                                require(bytes.size()+n<=Portable.LIMIT+51)
                                bytes.write(buf,0,n)
                            }
                        }
                        bytes.toByteArray()
                    }
                    runOnUiThread{reply.success(value)}
                }catch(e:Exception){runOnUiThread{reply.error("file",null,null)}}
            }.start()
            return
        }
        if(requestCode!=451){super.onActivityResult(requestCode,resultCode,data);return}
        val callback=pending?:return
        pending=null
        val uri=data?.data
        if(resultCode!=RESULT_OK||uri==null){callback.success(null);return}
        Thread {
            try {
                val mime=contentResolver.getType(uri)?:""
                require(mime.startsWith("image/")||mime.startsWith("text/")||mime=="application/pdf")
                val bytes=java.io.ByteArrayOutputStream()
                contentResolver.openInputStream(uri)!!.use { input ->
                    val buf=ByteArray(16384)
                    while(true){
                        val n=input.read(buf)
                        if(n<0) break
                        require(bytes.size()+n<=8388608)
                        bytes.write(buf,0,n)
                    }
                }
                runOnUiThread {callback.success(mapOf("mime" to mime,"file" to bytes.toByteArray()))}
            }catch(e:Exception){runOnUiThread{callback.error("import",null,null)}}
        }.start()
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Protect startup until Flutter reads the saved preference before showing records.
        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "life_os/storage")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "screenProtection" -> {
                        val flag = android.view.WindowManager.LayoutParams.FLAG_SECURE
                        if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                        result.success(null)
                    }
                    "version" -> result.success(packageManager.getPackageInfo(packageName,0).versionName)
"schedule" -> {
    try{Reminders.schedule(this,call.arguments as List<String>);result.success(null)}
    catch(e:Exception){result.error("schedule",null,null)}
}
"permission" -> if(android.os.Build.VERSION.SDK_INT>=33 && checkSelfPermission("android.permission.POST_NOTIFICATIONS")!=0){
    if(permission!=null)result.success(false) else {
        permission=result
        requestPermissions(arrayOf("android.permission.POST_NOTIFICATIONS"),455)
    }
}else result.success(Reminders.allowed(this))
"seal","open" -> Thread {
    try{
        require(android.os.Build.VERSION.SDK_INT>=26)
        val bytes=call.argument<ByteArray>("bytes")!!
        val password=call.argument<String>("password")!!.toCharArray()
        val value=if(call.method=="seal")Portable.seal(bytes,password) else Portable.open(bytes,password)
        runOnUiThread{result.success(value)}
    }catch(e:Exception){runOnUiThread{result.error("backup",null,null)}}
}.start()
"export" -> choose(call.arguments as ByteArray,result)
"import" -> choose(null,result)
"url" -> try {
 val uri=android.net.Uri.parse(call.arguments as String)
 require(uri.scheme in listOf("http","https") && !uri.host.isNullOrBlank())
 startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW,uri).addCategory(android.content.Intent.CATEGORY_BROWSABLE))
 result.success(null)
} catch(e:Exception){result.error("url",null,null)}
"pdf" -> Thread {
 try{
 val file=File.createTempFile("page",".pdf",cacheDir)
 try {
 file.writeBytes(call.arguments as ByteArray)
 android.os.ParcelFileDescriptor.open(file,android.os.ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
 android.graphics.pdf.PdfRenderer(fd).use { renderer ->
 renderer.openPage(0).use { page ->
 val bitmap=android.graphics.Bitmap.createBitmap(800,(800.0*page.height/page.width).toInt().coerceIn(1,2200),android.graphics.Bitmap.Config.ARGB_8888)
 bitmap.eraseColor(android.graphics.Color.WHITE)
 page.render(bitmap,null,null,android.graphics.pdf.PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
 val out=java.io.ByteArrayOutputStream()
 bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG,100,out)
 bitmap.recycle()
 runOnUiThread{result.success(out.toByteArray())}
 }}}
 }finally{file.delete()}
 }catch(e:Exception){runOnUiThread{result.error("pdf",null,null)}}
}.start()
"pick" -> pick(result)
                    "databasePath" -> result.success(File(noBackupFilesDir, "life_os.sqlite").path)
                    else -> result.notImplemented()
                }
            }
    }
}