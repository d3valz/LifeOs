package com.example.life_os

import android.app.*
import android.content.*
import android.os.Build
import java.text.SimpleDateFormat
import java.util.*

class Reminders : BroadcastReceiver() {
    override fun onReceive(context:Context,intent:Intent) {
        schedule(context,null,intent.action=="lifeos.due")
    }
    companion object {
        private const val channel="lifeos_reminders"
        fun allowed(c:Context):Boolean {
            val service=c.getSystemService(NotificationManager::class.java)
            if(Build.VERSION.SDK_INT>=24 && !service.areNotificationsEnabled())return false
            if(Build.VERSION.SDK_INT>=26 && service.getNotificationChannel(channel)?.importance==0)return false
            return Build.VERSION.SDK_INT<33 || c.checkSelfPermission("android.permission.POST_NOTIFICATIONS")==0
        }

        // Only local times are cached. No titles, balances, or notes.
        fun schedule(c:Context,replace:List<String>?,fire:Boolean=false) {
            val prefs=c.getSharedPreferences("reminder_times",Context.MODE_PRIVATE)
            val times=replace?.toSet()?:prefs.getStringSet("times",emptySet()).orEmpty()
            val manager=c.getSystemService(AlarmManager::class.java)
            val alarm=PendingIntent.getBroadcast(c,0,Intent(c,Reminders::class.java).setAction("lifeos.due"),PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            manager.cancel(alarm)
            val notices=c.getSystemService(NotificationManager::class.java)
            val format=SimpleDateFormat("yyyy-MM-dd HH:mm",Locale.US)
            val now=System.currentTimeMillis()
            val future=mutableSetOf<String>()
            var next=Long.MAX_VALUE
            var due=false
            if(allowed(c)){
                for(value in times){
                    val at=format.parse(value)?.time?:continue
                    if(at>now){future.add(value);next=minOf(next,at)}
                    else if(fire && now-at<86400000)due=true
                }
            }
            prefs.edit().putStringSet("times",future).apply()
            if(next<Long.MAX_VALUE)manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,next,alarm)
            if(replace!=null && times.isEmpty())notices.cancel(71)
            if(due){
                if(Build.VERSION.SDK_INT>=26)notices.createNotificationChannel(NotificationChannel(channel,"LifeOS reminders",NotificationManager.IMPORTANCE_DEFAULT))
                val builder=if(Build.VERSION.SDK_INT>=26)Notification.Builder(c,channel) else Notification.Builder(c)
                val open=PendingIntent.getActivity(c,1,Intent(c,MainActivity::class.java),PendingIntent.FLAG_IMMUTABLE)
                val notice=builder.setSmallIcon(android.R.drawable.ic_popup_reminder)
                    .setContentTitle("LifeOS").setContentText("Open LifeOS to review your reminders.")
                    .setContentIntent(open).setAutoCancel(true).setVisibility(Notification.VISIBILITY_PRIVATE).build()
                try{notices.notify(71,notice)}catch(_:SecurityException){}
            }
        }
    }
}