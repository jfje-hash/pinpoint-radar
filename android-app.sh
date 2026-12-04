#!/usr/bin/env bash
# 핀포인트 안드로이드 앱(APK) 만들기
# 같은 폴더의 웹 화면(home.html: 생활기기 제어 에이전트, index.html: 감시 레이더)과
# 나만의 LLM(pinpoint-llm.js 엔진 + pinpoint-llm.bin 모델)을 앱 안에 넣고 안드로이드 프로젝트를 만든 뒤 빌드한다.
# GitHub Actions(.github/workflows/app.yml)가 자동으로 실행한다. 노트북에서 직접 돌리려면 JDK 17, Gradle 8.7, Android SDK가 필요하다.
set -euo pipefail
cd "$(dirname "$0")"
for f in home.html index.html pinpoint-llm.js pinpoint-llm.bin manifest.webmanifest icon-maskable-512.png; do
  [ -f "$f" ] || { echo "::error::$f 파일이 저장소 맨 위에 없어요. 웹 파일을 먼저 올려 주세요."; exit 1; }
done

A=android
rm -rf "$A"
mkdir -p "$A/app/src/main/java/com/pinpoint/radar" "$A/app/src/main/assets/www" \
         "$A/app/src/main/res/values" "$A/app/src/main/res/mipmap-anydpi-v26" "$A/app/src/main/res/drawable-nodpi"

# 1) 웹 화면(생활기기 에이전트·감시 레이더)과 나만의 LLM을 앱 안에 넣는다
cp *.html pinpoint-llm.js pinpoint-llm.bin manifest.webmanifest icon-*.png "$A/app/src/main/assets/www/"
cp icon-maskable-512.png "$A/app/src/main/res/drawable-nodpi/ic_launcher_fg.png"

# 2) 빌드 설정(Android Gradle Plugin 8.5.2 · Gradle 8.7 · JDK 17)
cat > "$A/settings.gradle" <<'EOF_SETTINGS'
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = 'PinpointRadar'
include ':app'
EOF_SETTINGS

cat > "$A/build.gradle" <<'EOF_ROOT'
plugins {
    id 'com.android.application' version '8.5.2' apply false
}
EOF_ROOT

cat > "$A/gradle.properties" <<'EOF_PROPS'
org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
android.nonTransitiveRClass=true
EOF_PROPS

cat > "$A/app/build.gradle" <<'EOF_APP'
plugins {
    id 'com.android.application'
}

def buildNo = (System.getenv('GITHUB_RUN_NUMBER') ?: '1').toInteger()   // GitHub 빌드 번호 = 앱 버전(새 버전을 덮어 설치할 수 있게)

android {
    namespace 'com.pinpoint.radar'
    compileSdk 34

    defaultConfig {
        applicationId 'com.pinpoint.radar'
        minSdk 26
        targetSdk 34
        versionCode buildNo
        versionName "1.${buildNo}"
    }

    signingConfigs {
        release {
            storeFile file('pinpoint.jks')
            storePassword 'pinpoint-radar'
            keyAlias 'pinpoint'
            keyPassword 'pinpoint-radar'
        }
    }

    buildTypes {
        release {
            minifyEnabled false
            signingConfig signingConfigs.release
        }
    }

    compileOptions {
        sourceCompatibility JavaVersion.VERSION_17
        targetCompatibility JavaVersion.VERSION_17
    }

    lint {
        checkReleaseBuilds false
        abortOnError false
    }
}
EOF_APP

# 3) 앱 정보: 권한(카메라·인터넷·진동·연락처·전화), 같은 Wi-Fi의 기기(ESP32)와 http 통신 허용, 음성 인식·전화·카카오톡·텔레그램 앱 찾기
cat > "$A/app/src/main/AndroidManifest.xml" <<'EOF_MANIFEST'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.CAMERA" />
    <uses-permission android:name="android.permission.VIBRATE" />
    <!-- 음성으로 전화 걸기: 연락처에서 받는 사람 찾기 · 바로 걸기(처음 쓸 때 폰이 허락을 묻는다) -->
    <uses-permission android:name="android.permission.READ_CONTACTS" />
    <uses-permission android:name="android.permission.CALL_PHONE" />
    <uses-feature android:name="android.hardware.camera" android:required="false" />
    <uses-feature android:name="android.hardware.telephony" android:required="false" />

    <queries>
        <intent>
            <action android:name="android.intent.action.TTS_SERVICE" />
        </intent>
        <intent>
            <action android:name="android.speech.action.RECOGNIZE_SPEECH" />
        </intent>
        <intent>
            <action android:name="android.speech.RecognitionService" />
        </intent>
        <!-- 전화 앱 · 카카오톡 · 텔레그램(연락처의 텔레그램 통화 항목) -->
        <intent>
            <action android:name="android.intent.action.DIAL" />
            <data android:scheme="tel" />
        </intent>
        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:mimeType="vnd.android.cursor.item/vnd.org.telegram.messenger.android.call" />
        </intent>
        <package android:name="com.kakao.talk" />
        <package android:name="org.telegram.messenger" />
        <package android:name="org.telegram.messenger.web" />
    </queries>

    <application
        android:label="@string/app_name"
        android:icon="@mipmap/ic_launcher"
        android:roundIcon="@mipmap/ic_launcher"
        android:theme="@style/AppTheme"
        android:allowBackup="false"
        android:usesCleartextTraffic="true"
        android:hardwareAccelerated="true">
        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTask"
            android:configChanges="orientation|screenSize|screenLayout|smallestScreenSize|keyboard|keyboardHidden|navigation|uiMode|density"
            android:windowSoftInputMode="adjustResize">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>
    </application>
</manifest>
EOF_MANIFEST

cat > "$A/app/src/main/res/values/strings.xml" <<'EOF_STRINGS'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">핀포인트</string>
</resources>
EOF_STRINGS

cat > "$A/app/src/main/res/values/styles.xml" <<'EOF_STYLES'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="AppTheme" parent="android:Theme.Material.NoActionBar">
        <item name="android:windowBackground">@android:color/black</item>
        <item name="android:statusBarColor">@android:color/black</item>
        <item name="android:navigationBarColor">@android:color/black</item>
        <item name="android:colorAccent">#FFD447</item>
    </style>
</resources>
EOF_STYLES

cat > "$A/app/src/main/res/values/colors.xml" <<'EOF_COLORS'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="icon_bg">#000000</color>
</resources>
EOF_COLORS

cat > "$A/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml" <<'EOF_ICON'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/icon_bg" />
    <foreground android:drawable="@drawable/ic_launcher_fg" />
</adaptive-icon>
EOF_ICON

# 4) 앱 코드: 웹 화면을 띄우고 기기 통신·기기 찾기·음성 인식·조도 센서·카메라 권한·음성 안내·진동·파일 저장·연락처·전화 걸기를 휴대폰 기능으로 연결
cat > "$A/app/src/main/java/com/pinpoint/radar/MainActivity.java" <<'EOF_JAVA'
package com.pinpoint.radar;

import android.Manifest;
import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.ClipData;
import android.content.ContentValues;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.hardware.Sensor;
import android.hardware.SensorEvent;
import android.hardware.SensorEventListener;
import android.hardware.SensorManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.os.SystemClock;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.provider.ContactsContract;
import android.provider.MediaStore;
import android.speech.RecognizerIntent;
import android.speech.tts.TextToSpeech;
import android.speech.tts.UtteranceProgressListener;
import android.util.Base64;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.PermissionRequest;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.NetworkInterface;
import java.net.SocketTimeoutException;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

/**
 * 핀포인트 안드로이드 앱.
 * 웹 화면 두 개를 앱 안에 넣어 두고 WebView로 띄운다.
 *   www/home.html  : 생활기기 제어 AI 에이전트(첫 화면) — ESP32의 조명·커튼을 말·센서로 제어하고 결과를 확인
 *   www/index.html : 감시 레이더
 * - 앱 안의 파일을 https://appassets.androidplatform.net/ 주소로 열어 카메라(보안 연결 필요)를 쓸 수 있게 한다.
 * - 휴대폰 기능을 웹 화면에 연결한다(window.PinpointNative):
 *   기기와 HTTP 통신(같은 Wi-Fi의 ESP32), 기기 자동 찾기, 음성 인식, 조도 센서, 음성 안내, 진동, 파일·사진 저장,
 *   음성으로 전화 걸기(연락처 읽기 · 일반 전화 · 텔레그램 통화 · 카카오톡 열기).
 * - 측면 버튼 두 번 누르기 등으로 앱을 다시 열면 웹 화면에 알려 바로 말을 듣게 한다(설정에서 켠 경우).
 */
public class MainActivity extends Activity {
    private static final String HOST = "appassets.androidplatform.net";
    private static final String START = "https://" + HOST + "/www/home.html";
    private static final int REQ_CAMERA = 1;
    private static final int REQ_FILE = 2;
    private static final int REQ_SPEECH = 3;
    private static final int REQ_CONTACTS = 4;
    private static final int REQ_CALL = 5;
    // 텔레그램이 폰 연락처에 넣어 두는 항목(연락처 앱에서 '음성 통화'를 누르면 이 항목이 열린다)
    private static final String TG_PREFIX = "vnd.android.cursor.item/vnd.org.telegram.messenger.android.";
    private static final String TG_CALL = TG_PREFIX + "call";
    private static final String TG_PROFILE = TG_PREFIX + "profile";
    private static final String KAKAO = "com.kakao.talk";
    private static final String TELEGRAM = "org.telegram.messenger";

    private WebView web;
    private PermissionRequest pendingPermission;
    private ValueCallback<Uri[]> fileCallback;
    private TextToSpeech tts;
    private boolean ttsReady;
    private final ExecutorService pool = Executors.newCachedThreadPool();   // 통신은 화면 스레드 밖에서
    private String listenId;            // 음성 인식 결과를 돌려줄 요청 번호
    private String contactsId;          // 연락처 권한을 묻는 동안 기다리는 요청 번호
    private String callId, callNumber;  // 전화 권한을 묻는 동안 기다리는 요청 번호와 번호
    private SensorManager sensors;
    private Sensor lightSensor;
    private volatile boolean lightWanted;
    private final SensorEventListener lightListener = new SensorEventListener() {
        @Override
        public void onSensorChanged(SensorEvent e) {   // 조도(lux)가 바뀔 때마다 웹 화면으로
            if (web != null && e.values != null && e.values.length > 0) {
                web.evaluateJavascript("window.__nativeLight&&window.__nativeLight(" + e.values[0] + ")", null);
            }
        }

        @Override
        public void onAccuracyChanged(Sensor s, int accuracy) {
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);   // 감시·자율 모드 중 화면 꺼짐 방지
        WebView.setWebContentsDebuggingEnabled(true);   // 노트북 크롬(chrome://inspect)에서 문제를 볼 수 있게
        web = new WebView(this);
        web.setBackgroundColor(0xFF000000);
        setContentView(web);

        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);                    // 설정·기록 저장
        s.setMediaPlaybackRequiresUserGesture(false);    // 카메라 영상·경보음 자동 재생
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(true);
        s.setCacheMode(WebSettings.LOAD_DEFAULT);        // AI 모델을 한 번 받으면 캐시에서 다시 쓴다

        web.addJavascriptInterface(new Bridge(), "PinpointNative");
        web.setWebViewClient(new WebViewClient() {
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView view, WebResourceRequest request) {
                Uri u = request.getUrl();
                if (!HOST.equals(u.getHost())) return null;   // 그 밖의 주소(AI 모델 CDN 등)는 인터넷에서
                String path = u.getPath();
                if (path == null || path.equals("/") || path.isEmpty()) path = "/www/home.html";
                Map<String, String> headers = new HashMap<>();
                headers.put("Cache-Control", "no-cache");
                headers.put("Access-Control-Allow-Origin", "*");
                try {
                    InputStream in = getAssets().open(path.substring(1));
                    String type = mime(path);
                    return new WebResourceResponse(type, type.startsWith("text/") ? "utf-8" : null, 200, "OK", headers, in);
                } catch (IOException e) {
                    return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found", headers, null);
                }
            }

            @Override
            public boolean shouldOverrideUrlLoading(WebView view, WebResourceRequest request) {
                Uri u = request.getUrl();
                if (HOST.equals(u.getHost())) return false;   // 앱 안의 화면(home.html ↔ index.html)은 그대로
                try { startActivity(new Intent(Intent.ACTION_VIEW, u)); } catch (ActivityNotFoundException e) { /* 열 앱이 없으면 무시 */ }
                return true;   // 바깥 링크는 브라우저로
            }
        });
        web.setWebChromeClient(new WebChromeClient() {
            @Override
            public void onPermissionRequest(final PermissionRequest request) {
                runOnUiThread(() -> handlePermission(request));
            }

            @Override
            public boolean onShowFileChooser(WebView view, ValueCallback<Uri[]> callback, FileChooserParams params) {
                if (fileCallback != null) fileCallback.onReceiveValue(null);
                fileCallback = callback;
                // 웹 화면이 원하는 종류(영상·사진)대로, '여러 장 고르기'면 여러 장을 고를 수 있게(사진으로 인물 등록)
                String[] types = mimeTypes(params == null ? null : params.getAcceptTypes());
                Intent i = new Intent(Intent.ACTION_GET_CONTENT);
                i.addCategory(Intent.CATEGORY_OPENABLE);
                i.setType(types.length == 1 ? types[0] : "*/*");
                if (types.length > 1) i.putExtra(Intent.EXTRA_MIME_TYPES, types);
                if (params != null && params.getMode() == FileChooserParams.MODE_OPEN_MULTIPLE) i.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
                try {
                    startActivityForResult(i, REQ_FILE);
                } catch (ActivityNotFoundException e) {
                    fileCallback = null;
                    return false;
                }
                return true;
            }
        });

        tts = new TextToSpeech(this, status -> {
            ttsReady = status == TextToSpeech.SUCCESS;
            if (ttsReady) tts.setLanguage(Locale.KOREAN);
            // 음성 안내가 끝나면 웹 화면에 알린다: 되물은 뒤 마이크를 다시 켤 때 안내 목소리가 음성 인식에 섞이지 않게
            if (ttsReady) tts.setOnUtteranceProgressListener(new UtteranceProgressListener() {
                @Override
                public void onStart(String utteranceId) { }

                @Override
                public void onDone(String utteranceId) { spoken(); }

                @Override
                @SuppressWarnings("deprecation")
                public void onError(String utteranceId) { spoken(); }

                @Override
                public void onStop(String utteranceId, boolean interrupted) { spoken(); }
            });
        });

        web.loadUrl(START);
    }

    private static String[] mimeTypes(String[] accept) {   // "image/*,video/*" 같은 accept 값 → 종류 목록
        ArrayList<String> out = new ArrayList<>();
        if (accept != null) for (String a : accept) {
            if (a == null) continue;
            for (String t : a.split(",")) { t = t.trim(); if (t.contains("/")) out.add(t); }
        }
        if (out.isEmpty()) { out.add("video/*"); out.add("image/*"); }
        return out.toArray(new String[0]);
    }

    private static String mime(String path) {
        String p = path.toLowerCase(Locale.ROOT);
        if (p.endsWith(".html")) return "text/html";
        if (p.endsWith(".js") || p.endsWith(".mjs")) return "text/javascript";
        if (p.endsWith(".css")) return "text/css";
        if (p.endsWith(".json") || p.endsWith(".webmanifest")) return "application/json";
        if (p.endsWith(".png")) return "image/png";
        if (p.endsWith(".svg")) return "image/svg+xml";
        if (p.endsWith(".wasm")) return "application/wasm";
        return "application/octet-stream";
    }

    // 웹 화면이 카메라를 달라고 하면: 앱 카메라 권한이 있으면 바로 허용, 없으면 휴대폰 권한 창을 띄운다
    private void handlePermission(PermissionRequest request) {
        boolean wantsCamera = false;
        for (String r : request.getResources()) {
            if (PermissionRequest.RESOURCE_VIDEO_CAPTURE.equals(r)) wantsCamera = true;
        }
        if (!wantsCamera || request.getOrigin() == null || !HOST.equals(request.getOrigin().getHost())) {
            request.deny();
            return;
        }
        if (checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) {
            request.grant(new String[]{PermissionRequest.RESOURCE_VIDEO_CAPTURE});
        } else {
            if (pendingPermission != null) pendingPermission.deny();
            pendingPermission = request;
            requestPermissions(new String[]{Manifest.permission.CAMERA}, REQ_CAMERA);
        }
    }

    // 앱이 켜져 있을 때 다시 열면(측면 버튼 두 번 누르기 · 아이콘 · '하이 빅스비, 핀포인트 열어'): 웹 화면에 알려 바로 말을 듣게 한다
    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        if (web != null) web.evaluateJavascript("window.__nativeLaunch&&window.__nativeLaunch()", null);
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(requestCode, permissions, results);
        boolean granted = results != null && results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED;
        if (requestCode == REQ_CONTACTS) {   // 연락처 권한 → 연락처를 읽어 웹 화면으로
            final String id = contactsId;
            contactsId = null;
            if (id == null) return;
            if (granted) pool.execute(() -> reply(id, readContacts()));
            else reply(id, error("permission"));
            return;
        }
        if (requestCode == REQ_CALL) {   // 전화 권한 → 바로 걸기, 허락하지 않으면 전화 앱에 번호만 넣기
            String id = callId, number = callNumber;
            callId = null;
            callNumber = null;
            if (id == null) return;
            reply(id, granted ? placePhoneCall(number) : openDialer(number, "dial"));
            return;
        }
        if (requestCode != REQ_CAMERA || pendingPermission == null) return;
        if (results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED) {
            pendingPermission.grant(new String[]{PermissionRequest.RESOURCE_VIDEO_CAPTURE});
        } else {
            pendingPermission.deny();
            Toast.makeText(this, "카메라 권한이 있어야 해요. 설정 → 애플리케이션 → 핀포인트 → 권한에서 켜 주세요.", Toast.LENGTH_LONG).show();
        }
        pendingPermission = null;
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        if (requestCode == REQ_SPEECH) {   // 음성 인식 결과 → 웹 화면
            String id = listenId;
            listenId = null;
            if (id == null) return;
            ArrayList<String> texts = data == null ? null : data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS);
            if (resultCode == RESULT_OK && texts != null && !texts.isEmpty()) {
                JSONObject o = new JSONObject();
                safePut(o, "ok", true);
                safePut(o, "texts", new JSONArray(texts));
                reply(id, o);
            } else {
                reply(id, error(resultCode == RESULT_CANCELED ? "cancel" : "none"));
            }
            return;
        }
        if (requestCode == REQ_FILE && fileCallback != null) {
            Uri[] picked = null;
            if (resultCode == RESULT_OK && data != null) {
                ClipData clip = data.getClipData();   // 여러 장을 골랐으면 ClipData에 담겨 온다
                if (clip != null && clip.getItemCount() > 0) {
                    picked = new Uri[clip.getItemCount()];
                    for (int k = 0; k < picked.length; k++) picked[k] = clip.getItemAt(k).getUri();
                } else if (data.getData() != null) {
                    picked = new Uri[]{data.getData()};
                }
            }
            fileCallback.onReceiveValue(picked);
            fileCallback = null;
            return;
        }
        super.onActivityResult(requestCode, resultCode, data);
    }

    // 뒤로 가기: 열린 창(레이더의 대상·설정·사진)이 있으면 닫고, 앞 화면이 있으면 돌아가고, 없으면 앱을 나간다
    @Override
    public void onBackPressed() {
        web.evaluateJavascript(
            "(function(){var o=document.querySelector('.sheet.open')||document.querySelector('#viewer:not([hidden])');"
                + "if(o){document.dispatchEvent(new KeyboardEvent('keydown',{key:'Escape'}));return true}return false})()",
            value -> {
                if ("true".equals(value)) return;
                if (web.canGoBack()) web.goBack();
                else super.onBackPressed();
            });
    }

    @Override
    protected void onPause() {
        super.onPause();
        if (sensors != null) sensors.unregisterListener(lightListener);
        web.onPause();
    }

    @Override
    protected void onResume() {
        super.onResume();
        web.onResume();
        if (lightWanted && sensors != null && lightSensor != null) {
            sensors.registerListener(lightListener, lightSensor, SensorManager.SENSOR_DELAY_NORMAL);
        }
    }

    @Override
    protected void onDestroy() {
        pool.shutdownNow();
        if (sensors != null) sensors.unregisterListener(lightListener);
        if (tts != null) tts.shutdown();
        if (web != null) web.destroy();
        web = null;
        super.onDestroy();
    }

    private void toast(final String text) {
        runOnUiThread(() -> Toast.makeText(MainActivity.this, text, Toast.LENGTH_SHORT).show());
    }

    // 웹 화면의 window.__nativeReply(번호, 결과)로 결과를 돌려준다
    private void reply(final String id, final JSONObject res) {
        final String js = "window.__nativeReply&&window.__nativeReply(" + JSONObject.quote(id) + "," + res.toString() + ")";
        runOnUiThread(() -> { if (web != null) web.evaluateJavascript(js, null); });
    }

    private static JSONObject error(String message) {
        JSONObject o = new JSONObject();
        safePut(o, "ok", false);
        safePut(o, "error", message);
        return o;
    }

    private static void safePut(JSONObject o, String key, Object value) {
        try { o.put(key, value); } catch (Exception e) { /* 키가 비어 있을 때만 생김 */ }
    }

    private static String readText(InputStream in, int max) throws IOException {
        try (InputStream s = in) {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[8192];
            int n;
            while ((n = s.read(buf)) > 0) {
                out.write(buf, 0, n);
                if (out.size() > max) break;
            }
            return new String(out.toByteArray(), StandardCharsets.UTF_8);
        }
    }

    // 음성 안내가 끝났음(또는 멈춤)을 웹 화면에 알린다
    private void spoken() {
        runOnUiThread(() -> { if (web != null) web.evaluateJavascript("window.__nativeSpeakDone&&window.__nativeSpeakDone()", null); });
    }

    private static String cleanNumber(String number) {
        return number == null ? "" : number.replaceAll("[^0-9+*#]", "");
    }

    private static JSONObject done(String how) {
        JSONObject o = new JSONObject();
        safePut(o, "ok", true);
        safePut(o, "how", how);
        return o;
    }

    // 바로 걸기(전화 권한 필요). 막히면 전화 앱에 번호만 넣는다
    private JSONObject placePhoneCall(String n) {
        try {
            startActivity(new Intent(Intent.ACTION_CALL, Uri.fromParts("tel", n, null)));
            return done("call");
        } catch (SecurityException | ActivityNotFoundException e) {
            return openDialer(n, "dial");
        }
    }

    // 전화 앱에 번호만 넣기: 사람이 통화 버튼을 누른다(권한 불필요)
    private JSONObject openDialer(String n, String how) {
        try {
            startActivity(new Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", n, null)));
            return done(how);
        } catch (ActivityNotFoundException e) {
            return error("no_phone_app");
        }
    }

    // 폰 연락처 → [{id, name, nums:[{n, t}], star, tg, tgMime}] (t: 2 = 휴대폰, tg: 텔레그램 항목 번호)
    // 연락처는 이 앱의 화면에만 주고 어디로도 보내지 않는다.
    private JSONObject readContacts() {
        String[] cols = {ContactsContract.Data._ID, ContactsContract.Data.CONTACT_ID, ContactsContract.Data.DISPLAY_NAME,
            ContactsContract.Data.MIMETYPE, ContactsContract.Data.DATA1, ContactsContract.Data.DATA2, ContactsContract.Data.STARRED};
        String sel = ContactsContract.Data.MIMETYPE + " IN (?,?,?)";
        String[] args = {ContactsContract.CommonDataKinds.Phone.CONTENT_ITEM_TYPE, TG_CALL, TG_PROFILE};
        Map<Long, JSONObject> people = new LinkedHashMap<>();
        Map<Long, Set<String>> seen = new HashMap<>();
        try (Cursor c = getContentResolver().query(ContactsContract.Data.CONTENT_URI, cols, sel, args, null)) {
            if (c == null) return error("no_contacts");
            while (c.moveToNext()) {
                long dataId = c.getLong(0);
                long cid = c.getLong(1);
                String name = c.getString(2), mime = c.getString(3), data1 = c.getString(4);
                if (name == null || name.trim().isEmpty() || mime == null) continue;
                JSONObject p = people.get(cid);
                if (p == null) {
                    p = new JSONObject();
                    p.put("id", cid);
                    p.put("name", name);
                    p.put("nums", new JSONArray());
                    p.put("star", c.getInt(6) == 1);
                    people.put(cid, p);
                    seen.put(cid, new HashSet<>());
                }
                if (ContactsContract.CommonDataKinds.Phone.CONTENT_ITEM_TYPE.equals(mime)) {
                    String digits = data1 == null ? "" : data1.replaceAll("[^0-9+]", "");
                    String key = digits.startsWith("+82") ? "0" + digits.substring(3) : digits;   // +82 10…와 010…은 같은 번호
                    if (key.isEmpty() || !seen.get(cid).add(key)) continue;
                    JSONObject n = new JSONObject();
                    n.put("n", data1);
                    n.put("t", c.isNull(5) ? 0 : c.getInt(5));
                    p.getJSONArray("nums").put(n);
                } else if (TG_CALL.equals(mime) || (TG_PROFILE.equals(mime) && !p.has("tg"))) {
                    p.put("tg", dataId);   // 음성 통화 항목을 먼저, 없으면 대화창 항목
                    p.put("tgMime", mime);
                }
            }
        } catch (Exception e) {
            return error(e.getClass().getSimpleName());
        }
        JSONArray list = new JSONArray();
        for (JSONObject p : people.values()) list.put(p);
        JSONObject o = new JSONObject();
        safePut(o, "ok", true);
        safePut(o, "list", list);
        return o;
    }

    // 이 주소에 핀포인트 홈 기기(ESP32)가 있는지: /ping 응답에 "pinpoint-home"이 있으면 맞다
    private static boolean isPinpoint(String ip) {
        HttpURLConnection c = null;
        try {
            c = (HttpURLConnection) new URL("http://" + ip + "/ping").openConnection();
            c.setConnectTimeout(600);
            c.setReadTimeout(900);
            c.setUseCaches(false);
            if (c.getResponseCode() != 200) return false;
            return readText(c.getInputStream(), 4096).contains("\"pinpoint-home\"");
        } catch (Exception e) {
            return false;
        } finally {
            if (c != null) c.disconnect();
        }
    }

    /** 웹 화면에서 window.PinpointNative 로 부르는 휴대폰 기능 */
    private class Bridge {
        @JavascriptInterface
        public boolean isApp() {
            return true;
        }

        @JavascriptInterface
        public void speak(String text) {   // 음성 안내: 휴대폰의 한국어 음성 엔진
            if (ttsReady && text != null) tts.speak(text, TextToSpeech.QUEUE_FLUSH, null, "pinpoint");
            else spoken();   // 음성 엔진이 없으면 바로 '끝남'
        }

        @JavascriptInterface
        public void stopSpeaking() {   // 마이크를 켜기 전에 음성 안내를 멈춘다(안내가 음성 인식에 섞이지 않게)
            runOnUiThread(() -> { if (tts != null) tts.stop(); });
        }

        @JavascriptInterface
        public void vibrate(String pattern) {   // 웹의 진동 패턴 [켜짐, 꺼짐, 켜짐 …] 그대로
            try {
                Vibrator v = (Vibrator) getSystemService(VIBRATOR_SERVICE);
                if (v == null || !v.hasVibrator() || pattern == null) return;
                String[] parts = pattern.replaceAll("[\\[\\]\\s]", "").split(",");
                long[] timings = new long[parts.length + 1];   // 안드로이드는 '처음 기다림'부터 센다
                for (int i = 0; i < parts.length; i++) timings[i + 1] = Math.max(0L, Math.round(Double.parseDouble(parts[i])));
                v.vibrate(VibrationEffect.createWaveform(timings, -1));
            } catch (Exception e) {
                // 잘못된 패턴은 무시
            }
        }

        @JavascriptInterface
        public void saveImage(String dataUrl, String name) {   // 경보 사진을 사진첩(Pictures/Pinpoint)에 저장
            if (Build.VERSION.SDK_INT < 29) {
                toast("안드로이드 10 이상에서 저장할 수 있어요");
                return;
            }
            try {
                byte[] bytes = Base64.decode(dataUrl.substring(dataUrl.indexOf(',') + 1), Base64.DEFAULT);
                ContentValues cv = new ContentValues();
                cv.put(MediaStore.Images.Media.DISPLAY_NAME, name == null || name.isEmpty() ? "pinpoint.jpg" : name);
                cv.put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg");
                cv.put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Pinpoint");
                Uri uri = getContentResolver().insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, cv);
                if (uri == null) throw new IOException("저장 위치를 만들지 못함");
                try (OutputStream out = getContentResolver().openOutputStream(uri)) {
                    if (out == null) throw new IOException("파일을 열지 못함");
                    out.write(bytes);
                }
                toast("사진첩(Pictures/Pinpoint)에 저장했어요");
            } catch (Exception e) {
                toast("사진을 저장하지 못했어요");
            }
        }

        // 기록 파일(CSV 등)을 다운로드/Pinpoint 폴더에 저장하고 결과 문장을 돌려준다
        @JavascriptInterface
        public String saveText(String name, String mime, String text) {
            if (Build.VERSION.SDK_INT < 29) return "안드로이드 10 이상에서 저장할 수 있어요";
            String file = name == null || name.isEmpty() ? "pinpoint.txt" : name;
            try {
                ContentValues cv = new ContentValues();
                cv.put(MediaStore.MediaColumns.DISPLAY_NAME, file);
                cv.put(MediaStore.MediaColumns.MIME_TYPE, mime == null || mime.isEmpty() ? "text/plain" : mime);
                cv.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/Pinpoint");
                Uri uri = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, cv);
                if (uri == null) throw new IOException("저장 위치를 만들지 못함");
                try (OutputStream out = getContentResolver().openOutputStream(uri)) {
                    if (out == null) throw new IOException("파일을 열지 못함");
                    out.write((text == null ? "" : text).getBytes(StandardCharsets.UTF_8));
                }
                return "다운로드/Pinpoint 폴더에 저장했어요 (" + file + ")";
            } catch (Exception e) {
                return "저장하지 못했어요: " + e.getMessage();
            }
        }

        // 기기와 HTTP 통신. 앱이 직접 보내므로 웹 보안 제한(https 화면 → http 기기)에 걸리지 않는다.
        // 결과: {ok, status, body, ms} 또는 {ok:false, error, ms}
        @JavascriptInterface
        public void http(final String id, final String method, final String url, final String headers, final String body, final int timeoutMs) {
            pool.execute(() -> {
                JSONObject res = new JSONObject();
                long t0 = SystemClock.elapsedRealtime();
                HttpURLConnection c = null;
                try {
                    if (url == null || !(url.startsWith("http://") || url.startsWith("https://"))) throw new IOException("http 주소가 아니에요");
                    int to = Math.max(300, Math.min(timeoutMs, 30000));
                    c = (HttpURLConnection) new URL(url).openConnection();
                    c.setConnectTimeout(Math.min(to, 4000));
                    c.setReadTimeout(to);
                    c.setUseCaches(false);
                    c.setRequestMethod(method == null || method.isEmpty() ? "GET" : method);
                    if (headers != null && !headers.isEmpty()) {
                        JSONObject h = new JSONObject(headers);
                        Iterator<String> it = h.keys();
                        while (it.hasNext()) {
                            String k = it.next();
                            c.setRequestProperty(k, h.optString(k));
                        }
                    }
                    if (body != null && !body.isEmpty()) {
                        byte[] b = body.getBytes(StandardCharsets.UTF_8);
                        c.setDoOutput(true);
                        c.setFixedLengthStreamingMode(b.length);
                        try (OutputStream o = c.getOutputStream()) { o.write(b); }
                    }
                    int code = c.getResponseCode();
                    InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
                    res.put("ok", true);
                    res.put("status", code);
                    res.put("body", in == null ? "" : readText(in, 2 * 1024 * 1024));
                } catch (SocketTimeoutException e) {
                    safePut(res, "ok", false);
                    safePut(res, "error", "timeout");
                } catch (Exception e) {
                    safePut(res, "ok", false);
                    safePut(res, "error", e.getClass().getSimpleName() + (e.getMessage() == null ? "" : ": " + e.getMessage()));
                } finally {
                    if (c != null) c.disconnect();
                }
                safePut(res, "ms", SystemClock.elapsedRealtime() - t0);
                reply(id, res);
            });
        }

        // 같은 Wi-Fi(또는 이 폰의 핫스팟)에서 핀포인트 홈 기기를 찾는다: 폰 주소의 앞 세 자리(/24) 1~254번에 /ping
        @JavascriptInterface
        public void scan(final String id) {
            pool.execute(() -> {
                JSONObject res = new JSONObject();
                final List<String> found = Collections.synchronizedList(new ArrayList<>());
                List<String> nets = new ArrayList<>();
                List<String> mine = new ArrayList<>();
                try {
                    for (NetworkInterface ni : Collections.list(NetworkInterface.getNetworkInterfaces())) {
                        String name = ni.getName() == null ? "" : ni.getName().toLowerCase(Locale.ROOT);
                        if (!ni.isUp() || ni.isLoopback() || name.startsWith("rmnet") || name.startsWith("ccmni")
                                || name.startsWith("tun") || name.startsWith("dummy") || name.startsWith("v4-")
                                || name.startsWith("clat") || name.startsWith("ipsec")) continue;   // 모바일 데이터·VPN 제외
                        for (InetAddress a : Collections.list(ni.getInetAddresses())) {
                            if (!(a instanceof Inet4Address) || !a.isSiteLocalAddress()) continue;
                            byte[] b = a.getAddress();
                            String net = (b[0] & 255) + "." + (b[1] & 255) + "." + (b[2] & 255) + ".";
                            if (!nets.contains(net)) nets.add(net);
                            mine.add(a.getHostAddress());
                        }
                    }
                    ExecutorService ex = Executors.newFixedThreadPool(48);
                    for (String net : nets) {
                        for (int i = 1; i < 255; i++) {
                            final String ip = net + i;
                            if (mine.contains(ip)) continue;
                            ex.execute(() -> { if (isPinpoint(ip)) found.add(ip); });
                        }
                    }
                    ex.shutdown();
                    ex.awaitTermination(25, TimeUnit.SECONDS);
                    ex.shutdownNow();
                    res.put("ok", true);
                    synchronized (found) { res.put("found", new JSONArray(new ArrayList<>(found))); }
                    res.put("nets", new JSONArray(nets));
                } catch (Exception e) {
                    safePut(res, "ok", false);
                    safePut(res, "error", String.valueOf(e.getMessage()));
                }
                reply(id, res);
            });
        }

        // 음성 인식: 휴대폰(Google) 음성 인식 창을 띄우고 알아들은 문장들을 돌려준다
        @JavascriptInterface
        public void listen(final String id) {
            runOnUiThread(() -> {
                if (listenId != null) reply(listenId, error("cancel"));
                listenId = id;
                Intent i = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
                i.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
                i.putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ko-KR");
                i.putExtra(RecognizerIntent.EXTRA_PROMPT, "말씀하세요 (예: 불 꺼 줘 · 엄마한테 전화해 줘)");
                i.putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3);
                try {
                    startActivityForResult(i, REQ_SPEECH);
                } catch (ActivityNotFoundException e) {
                    listenId = null;
                    reply(id, error("이 폰에 음성 인식 앱(Google)이 없어요"));
                }
            });
        }

        // 조도 센서(lux) 켜기: 값이 바뀔 때마다 window.__nativeLight(값)을 부른다. 센서가 없으면 false
        @JavascriptInterface
        public boolean lightStart() {
            if (sensors == null) sensors = (SensorManager) getSystemService(SENSOR_SERVICE);
            if (sensors == null) return false;
            if (lightSensor == null) lightSensor = sensors.getDefaultSensor(Sensor.TYPE_LIGHT);
            if (lightSensor == null) return false;
            lightWanted = true;
            runOnUiThread(() -> sensors.registerListener(lightListener, lightSensor, SensorManager.SENSOR_DELAY_NORMAL));
            return true;
        }

        @JavascriptInterface
        public void lightStop() {
            lightWanted = false;
            runOnUiThread(() -> { if (sensors != null) sensors.unregisterListener(lightListener); });
        }

        // 연락처 읽기: 처음에는 폰이 연락처 권한을 묻는다. 결과 {ok, list} 또는 {ok:false, error:"permission"}
        @JavascriptInterface
        public void contacts(final String id) {
            runOnUiThread(() -> {
                if (checkSelfPermission(Manifest.permission.READ_CONTACTS) == PackageManager.PERMISSION_GRANTED) {
                    pool.execute(() -> reply(id, readContacts()));
                    return;
                }
                if (contactsId != null) reply(contactsId, error("cancel"));
                contactsId = id;
                requestPermissions(new String[]{Manifest.permission.READ_CONTACTS}, REQ_CONTACTS);
            });
        }

        // 일반 전화 걸기: 전화 권한이 있으면 바로 걸고, 없으면 권한을 묻는다. 결과 how: call(걸었음) · dial(전화 앱에 번호만)
        @JavascriptInterface
        public void call(final String id, final String number) {
            runOnUiThread(() -> {
                String n = cleanNumber(number);
                if (n.isEmpty()) { reply(id, error("no_number")); return; }
                if (checkSelfPermission(Manifest.permission.CALL_PHONE) == PackageManager.PERMISSION_GRANTED) {
                    reply(id, placePhoneCall(n));
                    return;
                }
                if (callId != null) reply(callId, error("cancel"));
                callId = id;
                callNumber = n;
                requestPermissions(new String[]{Manifest.permission.CALL_PHONE}, REQ_CALL);
            });
        }

        // 긴급 번호(112·119): 안드로이드는 다른 앱이 긴급 번호로 바로 거는 것을 막으므로 전화 앱에 번호를 넣어 사람이 누르게 한다
        @JavascriptInterface
        public void dial(final String id, final String number) {
            runOnUiThread(() -> {
                String n = cleanNumber(number);
                reply(id, n.isEmpty() ? error("no_number") : openDialer(n, "dialEmergency"));
            });
        }

        // 텔레그램 통화: 텔레그램이 폰 연락처에 넣어 둔 '음성 통화' 항목을 연다(연락처 앱에서 그 항목을 누르는 것과 같다)
        @JavascriptInterface
        public void telegramCall(final String id, final String dataId, final String mime) {
            runOnUiThread(() -> {
                String m = mime == null || mime.isEmpty() ? TG_CALL : mime;
                if (!m.startsWith(TG_PREFIX) || dataId == null || !dataId.matches("\\d+")) {
                    reply(id, error("no_telegram"));
                    return;
                }
                try {
                    Intent i = new Intent(Intent.ACTION_VIEW);
                    i.setDataAndType(Uri.withAppendedPath(ContactsContract.Data.CONTENT_URI, dataId), m);
                    startActivity(i);
                    reply(id, done(TG_PROFILE.equals(m) ? "telegramChat" : "telegram"));
                } catch (ActivityNotFoundException e) {
                    reply(id, error("not_installed"));
                } catch (Exception e) {
                    reply(id, error(e.getClass().getSimpleName()));
                }
            });
        }

        // 다른 앱 열기(카카오톡·텔레그램만). 카카오톡은 다른 앱이 보이스톡을 바로 거는 공식 방법이 없어서 앱을 열어 준다
        @JavascriptInterface
        public void openApp(final String id, final String pkg) {
            runOnUiThread(() -> {
                if (!KAKAO.equals(pkg) && !TELEGRAM.equals(pkg)) {
                    reply(id, error("not_allowed"));
                    return;
                }
                Intent i = getPackageManager().getLaunchIntentForPackage(pkg);
                if (i == null) {
                    reply(id, error("not_installed"));
                    return;
                }
                try {
                    startActivity(i);
                    reply(id, done("app"));
                } catch (Exception e) {
                    reply(id, error("not_installed"));
                }
            });
        }
    }
}
EOF_JAVA

# 5) 서명 열쇠(고정): 새 버전을 지우지 않고 덮어 설치할 수 있게 항상 같은 열쇠로 서명한다
base64 -d > "$A/app/pinpoint.jks" <<'EOF_KEY'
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
EOF_KEY

# 6) 빌드
(cd "$A" && gradle --no-daemon --stacktrace assembleRelease)
cp "$A/app/build/outputs/apk/release/app-release.apk" pinpoint-radar.apk
echo "완성: pinpoint-radar.apk ($(du -h pinpoint-radar.apk | cut -f1))"
