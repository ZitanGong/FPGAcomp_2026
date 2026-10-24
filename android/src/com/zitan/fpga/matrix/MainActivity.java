package com.zitan.fpga.matrix;

import android.Manifest;
import android.app.*;
import android.os.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.bluetooth.*;
import android.bluetooth.le.*;
import android.webkit.*;
import android.widget.ArrayAdapter;
import android.graphics.Color;
import android.net.Uri;
import org.json.JSONObject;
import java.util.*;

/** Offline UI + native GATT transport. No Internet, storage or account access. */
public final class MainActivity extends Activity {
 private final Handler ui=new Handler(Looper.getMainLooper());
 private WebView web;
 private BluetoothAdapter adapter;
 private BluetoothGatt gatt;
 private BluetoothGattCharacteristic tx,rx;
 private BluetoothLeScanner scanner;
 private boolean ready=false,writing=false,noResponse=false;
 private long generation=0,writeToken=0;
 private final ArrayDeque<byte[]> queue=new ArrayDeque<>();
 private final ArrayList<BluetoothDevice> devices=new ArrayList<>();
 private final HashSet<String> seen=new HashSet<>();
 private ArrayAdapter<String> labels;
 private AlertDialog chooser;
 private static final UUID CCCD=UUID.fromString("00002902-0000-1000-8000-00805f9b34fb");
 @Override public void onCreate(Bundle state){
  super.onCreate(state);getWindow().setStatusBarColor(Color.rgb(16,24,22));
  BluetoothManager manager=(BluetoothManager)getSystemService(BLUETOOTH_SERVICE);adapter=manager.getAdapter();
  web=new WebView(this);web.setBackgroundColor(Color.rgb(16,24,22));setContentView(web);
  web.setOnApplyWindowInsetsListener((view,insets)->{
   view.setPadding(insets.getSystemWindowInsetLeft(),insets.getSystemWindowInsetTop(),insets.getSystemWindowInsetRight(),insets.getSystemWindowInsetBottom());return insets;
  });
  WebSettings settings=web.getSettings();settings.setJavaScriptEnabled(true);settings.setDomStorageEnabled(true);
  settings.setAllowFileAccess(false);settings.setAllowContentAccess(false);
  settings.setAllowFileAccessFromFileURLs(false);settings.setAllowUniversalAccessFromFileURLs(false);
  web.addJavascriptInterface(new Bridge(),"AndroidNative");
  web.setWebViewClient(new WebViewClient(){
   @Override public boolean shouldOverrideUrlLoading(WebView view,WebResourceRequest request){
    String url=request.getUrl().toString();
    if(url.startsWith("file:///android_asset/"))return false;
    // Never put the privileged JS bridge on a remote page.
    if(url.startsWith("https://"))startActivity(new Intent(Intent.ACTION_VIEW,Uri.parse(url)));
    return true;
   }
  });
  web.loadUrl("file:///android_asset/matrix32.html");
 }
 private void event(String type,String value){ui.post(()->{if(web!=null)web.evaluateJavascript(
  "window.matrixNativeEvent&&window.matrixNativeEvent("+JSONObject.quote(type)+","+JSONObject.quote(value)+");",null);});}
 private boolean permitted(){
  if(Build.VERSION.SDK_INT>=31)return checkSelfPermission(Manifest.permission.BLUETOOTH_SCAN)==PackageManager.PERMISSION_GRANTED && checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT)==PackageManager.PERMISSION_GRANTED;
  return checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED;
 }
 private final class Bridge {
  @JavascriptInterface public void scan(){ui.post(()->beginScan());}
  @JavascriptInterface public void disconnect(){ui.post(()->close("已断开"));}
  @JavascriptInterface public void send(String hex){ui.post(()->{
   try{if(hex.length()<8 || hex.length()>40 || (hex.length()&1)!=0)throw new Exception("帧长度错误");
    byte[] data=new byte[hex.length()/2];for(int i=0;i<data.length;i++)data[i]=(byte)Integer.parseInt(hex.substring(i*2,i*2+2),16);
    if((data[0]&255)!=165 || (data[2]&255)!=data.length-4 || crc(data,1,data.length-1)!=(data[data.length-1]&255))throw new Exception("帧校验错误");
    enqueue(data);
   }catch(Exception e){event("log",e.getMessage());}
  });}
 }
 private void beginScan(){
  if(adapter==null){event("log","此手机没有蓝牙适配器");return;}
  if(!permitted()){
   requestPermissions(Build.VERSION.SDK_INT>=31?new String[]{Manifest.permission.BLUETOOTH_SCAN,Manifest.permission.BLUETOOTH_CONNECT}:new String[]{Manifest.permission.ACCESS_FINE_LOCATION},7);return;
  }
  if(!adapter.isEnabled()){startActivityForResult(new Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE),8);return;}
  close("开始扫描");devices.clear();seen.clear();labels=new ArrayAdapter<>(this,android.R.layout.simple_list_item_1);
  chooser=new AlertDialog.Builder(this).setTitle("选择你的 ATK-BLE02").setAdapter(labels,(d,index)->{
   if(index<devices.size()){BluetoothDevice dev=devices.get(index);stopScan();connect(dev);}
  }).setNegativeButton("取消",(d,w)->stopScan()).create();
  chooser.setOnCancelListener(d->stopScan());chooser.show();
  try{scanner=adapter.getBluetoothLeScanner();scanner.startScan(null,new ScanSettings.Builder().setScanMode(ScanSettings.SCAN_MODE_LOW_LATENCY).build(),scanCallback);
   final long scanGeneration=generation;
   ui.postDelayed(()->{if(scanGeneration!=generation)return;stopScan();if(labels!=null && labels.getCount()==0)event("log","未发现设备：检查模块供电；安卓11及以下也需开启系统定位开关。");},12000);
  }catch(Exception e){stopScan();event("log",e.toString());}
 }
 @Override public void onRequestPermissionsResult(int request,String[] permissions,int[] grants){super.onRequestPermissionsResult(request,permissions,grants);if(request==7){if(permitted())beginScan();else event("log","需要附近设备权限才能扫描并连接；安卓11及以下使用定位权限进行BLE发现。");}}
 @Override protected void onActivityResult(int request,int result,Intent data){super.onActivityResult(request,result,data);if(request==8 && result==RESULT_OK)beginScan();}
 private final ScanCallback scanCallback=new ScanCallback(){
  @Override public void onScanResult(int type,ScanResult result){ui.post(()->{
   if(scanner==null)return;BluetoothDevice dev=result.getDevice();String address=dev.getAddress();
   if(seen.add(address)){devices.add(dev);String name=dev.getName();labels.add((name==null?"未命名BLE设备":name)+"\n"+address+"  "+result.getRssi()+" dBm");}
  });}
  @Override public void onScanFailed(int code){event("log","扫描失败，系统代码 "+code);ui.post(()->stopScan());}
 };
 private void stopScan(){if(scanner!=null){try{scanner.stopScan(scanCallback);}catch(Exception ignored){}scanner=null;}}
 private void connect(BluetoothDevice dev){
  event("log","连接 "+dev.getAddress());
  try{gatt=dev.connectGatt(this,false,callback,BluetoothDevice.TRANSPORT_LE);}catch(Exception e){close(e.toString());}
 }
 private final BluetoothGattCallback callback=new BluetoothGattCallback(){
  @Override public void onConnectionStateChange(BluetoothGatt client,int status,int state){ui.post(()->{
   if(client!=gatt){client.close();return;}
   if(status!=BluetoothGatt.GATT_SUCCESS || state==BluetoothProfile.STATE_DISCONNECTED){close("BLE链路断开，系统代码 "+status);return;}
   if(state==BluetoothProfile.STATE_CONNECTED){client.requestConnectionPriority(BluetoothGatt.CONNECTION_PRIORITY_HIGH);if(!client.discoverServices())close("不能发现BLE服务");}
  });}
  @Override public void onServicesDiscovered(BluetoothGatt client,int status){ui.post(()->{
   if(client!=gatt)return;if(status!=BluetoothGatt.GATT_SUCCESS){close("服务发现失败 "+status);return;}
   // Pair notification/write characteristics from the SAME service, so a
   // battery notification cannot accidentally become the UART receive stream.
   for(BluetoothGattService service:client.getServices()){
    BluetoothGattCharacteristic n=null,w=null;
    for(BluetoothGattCharacteristic ch:service.getCharacteristics()){
     int p=ch.getProperties();if(n==null && (p&(BluetoothGattCharacteristic.PROPERTY_NOTIFY|BluetoothGattCharacteristic.PROPERTY_INDICATE))!=0)n=ch;
     if(w==null && (p&(BluetoothGattCharacteristic.PROPERTY_WRITE|BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE))!=0)w=ch;
    }
    if(n!=null && w!=null){rx=n;tx=w;break;}
   }
   if(rx==null || tx==null){close("没有找到同服务的透传通知/写特征");return;}
   noResponse=(tx.getProperties()&BluetoothGattCharacteristic.PROPERTY_WRITE)==0;
   BluetoothGattDescriptor d=rx.getDescriptor(CCCD);
   if(d==null || !client.setCharacteristicNotification(rx,true)){close("模块无法开启通知");return;}
   byte[] value=(rx.getProperties()&BluetoothGattCharacteristic.PROPERTY_NOTIFY)!=0?BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE:BluetoothGattDescriptor.ENABLE_INDICATION_VALUE;
   boolean ok;if(Build.VERSION.SDK_INT>=33)ok=client.writeDescriptor(d,value)==0;else{d.setValue(value);ok=client.writeDescriptor(d);}
   if(!ok)close("通知描述符写入失败");
  });}
  @Override public void onDescriptorWrite(BluetoothGatt client,BluetoothGattDescriptor d,int status){ui.post(()->{
   if(client!=gatt || !CCCD.equals(d.getUuid()))return;
   if(status!=BluetoothGatt.GATT_SUCCESS){close("通知开启失败 "+status);return;}
   ready=true;event("connected",client.getDevice().getName()==null?"原生BLE已连接":client.getDevice().getName());
  });}
  @Override public void onCharacteristicChanged(BluetoothGatt client,BluetoothGattCharacteristic ch){if(Build.VERSION.SDK_INT<33 && client==gatt)notifyBytes(ch.getValue());}
  @Override public void onCharacteristicChanged(BluetoothGatt client,BluetoothGattCharacteristic ch,byte[] value){if(client==gatt)notifyBytes(value);}
  @Override public void onCharacteristicWrite(BluetoothGatt client,BluetoothGattCharacteristic ch,int status){ui.post(()->{
   if(client!=gatt || !writing || noResponse)return;
   if(status!=BluetoothGatt.GATT_SUCCESS){close("BLE写入失败 "+status);return;}writing=false;writeToken++;drain();
  });}
 };
 private void notifyBytes(byte[] value){if(value==null)return;StringBuilder hex=new StringBuilder();for(byte b:value)hex.append(String.format(Locale.ROOT,"%02x",b&255));event("data",hex.toString());}
 private void enqueue(byte[] packet){
  if(!ready || gatt==null){event("log","蓝牙通道尚未就绪，指令未发送");return;}
  int cmd=packet[1]&255;
  if(cmd==0x21 || cmd==0x0e || cmd==2)queue.removeIf(p->p[1]==packet[1]);
  if(queue.size()>32){close("命令积压，已断开并让固件自动松键");return;}
  queue.add(packet);drain();
 }
 private void drain(){
  if(writing || !ready || queue.isEmpty() || gatt==null)return;
  byte[] data=queue.removeFirst();writing=true;long token=++writeToken;
  try{int kind=noResponse?BluetoothGattCharacteristic.WRITE_TYPE_NO_RESPONSE:BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT;
   boolean ok;if(Build.VERSION.SDK_INT>=33)ok=gatt.writeCharacteristic(tx,data,kind)==0;else{tx.setWriteType(kind);tx.setValue(data);ok=gatt.writeCharacteristic(tx);}
   if(!ok){writing=false;close("蓝牙发送请求被系统拒绝");return;}
   // No-response writes are paced locally; do not advance twice on an optional
   // callback. With-response writes wait for the actual GATT completion.
   ui.postDelayed(()->{if(writing && token==writeToken){if(noResponse){writing=false;drain();}else close("蓝牙写入超时");}},noResponse?25:2500);
  }catch(Exception e){close(e.toString());}
 }
 private static int crc(byte[] data,int from,int until){int c=0;for(int k=from;k<until;k++){c^=data[k]&255;for(int j=0;j<8;j++)c=(c&128)!=0?((c<<1)^7)&255:(c<<1)&255;}return c;}
 private static byte[] off(int cmd,int length){byte[] d=new byte[length+4];d[0]=(byte)165;d[1]=(byte)cmd;d[2]=(byte)length;d[d.length-1]=(byte)crc(d,1,d.length-1);return d;}
 private void close(String reason){
  stopScan();ready=false;writing=false;queue.clear();writeToken++;generation++;
  BluetoothGatt old=gatt;gatt=null;tx=rx=null;if(old!=null){try{old.disconnect();}catch(Exception ignored){}old.close();}
  event("disconnected",reason);
 }
 @Override protected void onPause(){
  super.onPause();if(ready){queue.clear();enqueue(off(0x21,5));enqueue(off(0x0e,3));long current=generation;ui.postDelayed(()->{if(current==generation)close("应用切到后台，已松键并断开");},250);}
 }
 @Override protected void onDestroy(){close("应用关闭");if(web!=null){web.removeJavascriptInterface("AndroidNative");web.destroy();web=null;}super.onDestroy();}
}
