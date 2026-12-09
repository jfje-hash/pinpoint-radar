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
         "$A/app/src/main/res/values" "$A/app/src/main/res/mipmap-anydpi-v26" "$A/app/src/main/res/drawable-nodpi" \
         "$A/app/src/main/res/xml"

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

# 3) 앱 정보: 권한(카메라·인터넷·진동·연락처·전화·AI 전화 비서), 같은 Wi-Fi의 기기(ESP32)와 http 통신 허용, 음성 인식·전화·카카오톡·텔레그램 앱 찾기
cat > "$A/app/src/main/AndroidManifest.xml" <<'EOF_MANIFEST'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.CAMERA" />
    <uses-permission android:name="android.permission.VIBRATE" />
    <!-- 음성으로 전화 걸기: 연락처에서 받는 사람 찾기 · 바로 걸기(처음 쓸 때 폰이 허락을 묻는다) -->
    <uses-permission android:name="android.permission.READ_CONTACTS" />
    <uses-permission android:name="android.permission.CALL_PHONE" />
    <!-- AI 전화 비서: 전화 온 것 알기 · 건 사람 번호 · 대신 받고 끊기 · 통화 중 듣기 · 스피커·음량 · 화면 켜 두기 · 결과 알림 -->
    <uses-permission android:name="android.permission.READ_PHONE_STATE" />
    <uses-permission android:name="android.permission.READ_CALL_LOG" />
    <uses-permission android:name="android.permission.ANSWER_PHONE_CALLS" />
    <uses-permission android:name="android.permission.RECORD_AUDIO" />
    <uses-permission android:name="android.permission.MODIFY_AUDIO_SETTINGS" />
    <uses-permission android:name="android.permission.WAKE_LOCK" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-feature android:name="android.hardware.microphone" android:required="false" />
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
        <!-- AI 전화 비서(접근성 서비스): 설정 → 접근성 → 설치된 앱 → 핀포인트 AI 전화 비서에서 켠다 -->
        <service
            android:name=".CallAssistService"
            android:label="@string/aicall_label"
            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE"
            android:exported="true">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService" />
            </intent-filter>
            <meta-data
                android:name="android.accessibilityservice"
                android:resource="@xml/aicall_service" />
        </service>
        <!-- 알림의 'AI 멈추고 내가 통화' 버튼 -->
        <receiver
            android:name=".CallAssistService$StopReceiver"
            android:exported="false" />
    </application>
</manifest>
EOF_MANIFEST

cat > "$A/app/src/main/res/values/strings.xml" <<'EOF_STRINGS'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">핀포인트</string>
    <string name="aicall_label">핀포인트 AI 전화 비서</string>
    <string name="aicall_desc">전화가 와서 정한 시간(기본 10초) 안에 받지 않으면 AI 비서가 대신 받아 스피커폰으로 용건을 듣고, 끝나면 요약을 알려 줍니다. AI는 첫마디에 AI 비서라고 밝힙니다. 받기·스피커 버튼을 누르고 통화 중에 상대 말을 듣기 위해 이 권한이 필요합니다. 화면 내용은 그 버튼을 찾는 데만 쓰고 어디로도 보내지 않습니다.</string>
</resources>
EOF_STRINGS

# AI 전화 비서 접근성 서비스 설정: 화면(통화 화면·알림)의 받기·스피커 버튼을 찾을 수 있게
cat > "$A/app/src/main/res/xml/aicall_service.xml" <<'EOF_A11Y'
<?xml version="1.0" encoding="utf-8"?>
<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android"
    android:description="@string/aicall_desc"
    android:accessibilityEventTypes="typeWindowStateChanged"
    android:accessibilityFeedbackType="feedbackGeneric"
    android:accessibilityFlags="flagRetrieveInteractiveWindows"
    android:canRetrieveWindowContent="true"
    android:notificationTimeout="300"
    android:settingsActivity="com.pinpoint.radar.MainActivity" />
EOF_A11Y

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
import android.media.MediaRecorder;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Environment;
import android.os.SystemClock;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.provider.ContactsContract;
import android.provider.MediaStore;
import android.provider.Settings;
import android.speech.RecognizerIntent;
import android.speech.tts.TextToSpeech;
import android.speech.tts.UtteranceProgressListener;
import android.speech.tts.Voice;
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

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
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
import java.util.Arrays;
import java.util.Calendar;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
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
 * - AI 전화 비서(CallAssistService)의 설정·권한·녹음·연습·통화 기록을 웹 화면에 연결한다(aiCall… 함수).
 */
public class MainActivity extends Activity {
    private static final String HOST = "appassets.androidplatform.net";
    private static final String START = "https://" + HOST + "/www/home.html";
    private static final int REQ_CAMERA = 1;
    private static final int REQ_FILE = 2;
    private static final int REQ_SPEECH = 3;
    private static final int REQ_CONTACTS = 4;
    private static final int REQ_CALL = 5;
    private static final int REQ_AICALL = 6;
    private static final String PREVIEW = "aicall-preview";   // AI 목소리 들어 보기(끝나도 웹 화면의 '안내 끝'으로 치지 않는다)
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
    private volatile boolean listenBias = false;           // 음성 인식에 연락처 이름을 알려 줄지(웹 화면의 설정, 기본은 끔)
    private volatile ArrayList<String> biasCache = null;   // 알려 줄 연락처 이름(10분 동안 다시 쓰기)
    private volatile long biasAt = 0;
    private String contactsId;          // 연락처 권한을 묻는 동안 기다리는 요청 번호
    private String callId, callNumber;  // 전화 권한을 묻는 동안 기다리는 요청 번호와 번호
    private SensorManager sensors;
    private Sensor lightSensor;
    private volatile boolean lightWanted;
    // AI 전화 비서: 권한을 묻는 동안 기다리는 요청 번호 · 문장 녹음 · 글자로 대화 연습 · 목소리를 바꿔 들어 봤는지
    private String aiPermId;
    private MediaRecorder clipRec;
    private String clipLine;
    private File clipTmp;
    private long clipT0;
    private CallBrain chat;
    private volatile boolean voiceChanged;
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
                if (path.startsWith("/aicall/")) return serveAiFile(path.substring(8));   // AI 전화 비서 녹음(통화 기록 · 내 목소리 문장)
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
                public void onDone(String utteranceId) { if (!PREVIEW.equals(utteranceId)) spoken(); }

                @Override
                @SuppressWarnings("deprecation")
                public void onError(String utteranceId) { if (!PREVIEW.equals(utteranceId)) spoken(); }

                @Override
                public void onStop(String utteranceId, boolean interrupted) { if (!PREVIEW.equals(utteranceId)) spoken(); }
            });
        });

        // AI 전화 비서 알림을 눌러 열었으면 그 칸으로(이때는 말 듣기를 시작하지 않는다)
        web.loadUrl(isAiCallIntent(getIntent()) ? START + "#aicall" : START);
    }

    private static boolean isAiCallIntent(Intent i) {
        return i != null && i.getBooleanExtra("aicall", false);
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
        if (web == null) return;
        if (isAiCallIntent(intent)) web.evaluateJavascript("window.__nativeAiCall&&window.__nativeAiCall()", null);
        else web.evaluateJavascript("window.__nativeLaunch&&window.__nativeLaunch()", null);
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
        if (requestCode == REQ_AICALL) {   // AI 전화 비서 권한 → 지금 상태를 웹 화면으로
            String id = aiPermId;
            aiPermId = null;
            if (id != null) reply(id, aiState());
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
        abortClipRec();   // 화면을 떠나면 녹음 중이던 문장은 버린다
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

    // 폰 연락처 → [{id, name, nums:[{n, t}], star, tg, tgMime, aka}] (t: 2 = 휴대폰, tg: 텔레그램 항목 번호, aka: 별명·발음)
    // 연락처는 이 앱의 화면에만 주고 어디로도 보내지 않는다.
    private JSONObject readContacts() {
        String[] cols = {ContactsContract.Data._ID, ContactsContract.Data.CONTACT_ID, ContactsContract.Data.DISPLAY_NAME,
            ContactsContract.Data.MIMETYPE, ContactsContract.Data.DATA1, ContactsContract.Data.DATA2, ContactsContract.Data.STARRED,
            ContactsContract.Data.DATA7, ContactsContract.Data.DATA9};
        String sel = ContactsContract.Data.MIMETYPE + " IN (?,?,?,?,?)";
        String[] args = {ContactsContract.CommonDataKinds.Phone.CONTENT_ITEM_TYPE, TG_CALL, TG_PROFILE,
            ContactsContract.CommonDataKinds.Nickname.CONTENT_ITEM_TYPE, ContactsContract.CommonDataKinds.StructuredName.CONTENT_ITEM_TYPE};
        Map<Long, JSONObject> people = new LinkedHashMap<>();
        Map<Long, Set<String>> seen = new HashMap<>();
        Map<Long, Set<String>> aka = new HashMap<>();   // 별명 · 발음(이름 칸의 '발음'에 적은 것: Kim Sungje → 김성제)
        try (Cursor c = getContentResolver().query(ContactsContract.Data.CONTENT_URI, cols, sel, args, null)) {
            if (c == null) return error("no_contacts");
            while (c.moveToNext()) {
                long dataId = c.getLong(0);
                long cid = c.getLong(1);
                String name = c.getString(2), mime = c.getString(3), data1 = c.getString(4);
                if (name == null || name.trim().isEmpty() || mime == null) continue;
                boolean nick = ContactsContract.CommonDataKinds.Nickname.CONTENT_ITEM_TYPE.equals(mime);
                if (nick || ContactsContract.CommonDataKinds.StructuredName.CONTENT_ITEM_TYPE.equals(mime)) {
                    Set<String> a = aka.get(cid);
                    if (a == null) { a = new LinkedHashSet<>(); aka.put(cid, a); }
                    if (nick) addAka(a, data1, name);
                    else {
                        String given = c.getString(7), family = c.getString(8);   // 발음: 이름 · 성
                        addAka(a, (family == null ? "" : family.trim()) + (given == null ? "" : given.trim()), name);
                        addAka(a, given, name);
                    }
                    continue;
                }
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
        for (Map.Entry<Long, JSONObject> e : people.entrySet()) {   // 전화번호·텔레그램이 있는 사람만(별명만 있는 사람은 걸 수 없다)
            Set<String> a = aka.get(e.getKey());
            if (a != null && !a.isEmpty()) {
                JSONArray arr = new JSONArray();
                for (String x : a) { arr.put(x); if (arr.length() >= 4) break; }
                safePut(e.getValue(), "aka", arr);
            }
            list.put(e.getValue());
        }
        JSONObject o = new JSONObject();
        safePut(o, "ok", true);
        safePut(o, "list", list);
        return o;
    }

    // 별명·발음 하나 더하기: 두 글자 이상, 이름과 다른 것만
    private static void addAka(Set<String> set, String s, String name) {
        if (s == null) return;
        String t = s.trim();
        if (t.length() < 2 || t.length() > 20) return;
        if (t.replace(" ", "").equalsIgnoreCase(name == null ? "" : name.replace(" ", ""))) return;
        set.add(t);
    }

    // 음성 인식에 알려 줄 연락처 이름(안드로이드 13+, 연락처 권한이 있고 웹 화면에서 켰을 때만): 즐겨찾기 먼저, 200개까지
    // 음성 인식이 '성제'를 더 흔한 '성재'로 적는 일을 줄인다. 이름은 폰의 음성 인식 앱에만 간다.
    private ArrayList<String> biasNames() {
        if (!listenBias || Build.VERSION.SDK_INT < 33 || checkSelfPermission(Manifest.permission.READ_CONTACTS) != PackageManager.PERMISSION_GRANTED) return null;
        long now = System.currentTimeMillis();
        ArrayList<String> cached = biasCache;
        if (cached != null && now - biasAt < 10 * 60 * 1000L) return cached;
        LinkedHashSet<String> names = new LinkedHashSet<>();
        String[] cols = {ContactsContract.Contacts.DISPLAY_NAME};
        try (Cursor c = getContentResolver().query(ContactsContract.Contacts.CONTENT_URI, cols,
                ContactsContract.Contacts.HAS_PHONE_NUMBER + "=1", null, ContactsContract.Contacts.STARRED + " DESC")) {
            if (c != null) while (c.moveToNext() && names.size() < 200) {
                String n = c.getString(0);
                if (n == null) continue;
                n = n.replaceAll("\\(.*?\\)|\\[.*?\\]", " ").replaceAll("[^\\uAC00-\\uD7A3A-Za-z ]", " ").trim().replaceAll("\\s+", " ");
                if (n.length() >= 2 && n.length() <= 12) names.add(n);
            }
        } catch (Exception e) {
            return null;
        }
        cached = new ArrayList<>(names);
        biasCache = cached;
        biasAt = now;
        return cached;
    }

    // ---------- AI 전화 비서 ----------
    private static String[] aiPermList() {
        List<String> p = new ArrayList<>(Arrays.asList(Manifest.permission.RECORD_AUDIO, Manifest.permission.READ_PHONE_STATE,
            Manifest.permission.READ_CALL_LOG, Manifest.permission.ANSWER_PHONE_CALLS, Manifest.permission.READ_CONTACTS));
        if (Build.VERSION.SDK_INT >= 33) p.add(Manifest.permission.POST_NOTIFICATIONS);
        return p.toArray(new String[0]);
    }

    private boolean has(String perm) {
        return checkSelfPermission(perm) == PackageManager.PERMISSION_GRANTED;
    }

    // 설정 → 접근성에서 'AI 전화 비서'를 켰는지
    private boolean a11yEnabled() {
        try {
            String s = Settings.Secure.getString(getContentResolver(), Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES);
            if (s == null) return false;
            String full = getPackageName() + "/" + CallAssistService.class.getName();
            String shortName = getPackageName() + "/.CallAssistService";
            for (String part : s.split(":")) {
                if (part.equalsIgnoreCase(full) || part.equalsIgnoreCase(shortName)) return true;
            }
        } catch (Exception e) { /* 못 읽으면 꺼진 것으로 */ }
        return false;
    }

    // 준비 상태: 권한 · 접근성 · 음성 인식 · 설정
    private JSONObject aiState() {
        JSONObject o = new JSONObject();
        JSONObject perms = new JSONObject();
        safePut(perms, "mic", has(Manifest.permission.RECORD_AUDIO));
        safePut(perms, "phone", has(Manifest.permission.READ_PHONE_STATE));
        safePut(perms, "calllog", has(Manifest.permission.READ_CALL_LOG));
        safePut(perms, "answer", has(Manifest.permission.ANSWER_PHONE_CALLS));
        safePut(perms, "contacts", has(Manifest.permission.READ_CONTACTS));
        safePut(perms, "notify", Build.VERSION.SDK_INT < 33 || has(Manifest.permission.POST_NOTIFICATIONS));
        safePut(o, "ok", true);
        safePut(o, "perms", perms);
        safePut(o, "a11y", a11yEnabled());
        safePut(o, "running", CallAssistService.instance != null);
        safePut(o, "api", Build.VERSION.SDK_INT);
        safePut(o, "maker", Build.MANUFACTURER);
        safePut(o, "sttPossible", CallAssistService.sttPossible(this));
        safePut(o, "sttTest", AiCall.sttTest(this));
        safePut(o, "settings", AiCall.settings(this));
        return o;
    }

    // 웹 화면이 /aicall/… 로 녹음 파일을 받는다: 통화 기록(call-….wav) · 내 목소리 문장(voice/줄번호.m4a)
    private WebResourceResponse serveAiFile(String rel) {
        Map<String, String> h = new HashMap<>();
        h.put("Cache-Control", "no-store");
        h.put("Access-Control-Allow-Origin", "*");
        File f = null;
        String type = "audio/wav";
        if (rel.startsWith("voice/") && rel.endsWith(".m4a")) {
            String line = rel.substring(6, rel.length() - 4);
            if (AiCall.validLine(line)) f = AiCall.clip(this, line);
            type = "audio/mp4";
        } else if (AiCall.validName(rel) && rel.endsWith(".wav")) {
            f = new File(AiCall.dir(this), rel);
        }
        if (f == null || !f.isFile()) return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found", h, null);
        try {
            byte[] all = readBytes(new FileInputStream(f), 8 * 1024 * 1024);
            h.put("Content-Length", String.valueOf(all.length));
            return new WebResourceResponse(type, null, 200, "OK", h, new ByteArrayInputStream(all));
        } catch (IOException e) {
            return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found", h, null);
        }
    }

    private static byte[] readBytes(InputStream in, int max) throws IOException {
        try (InputStream s = in) {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[16384];
            int n;
            while ((n = s.read(buf)) > 0) {
                out.write(buf, 0, n);
                if (out.size() > max) throw new IOException("too big");
            }
            return out.toByteArray();
        }
    }

    // 문장 녹음을 멈추고 버린다
    private synchronized void abortClipRec() {
        if (clipRec == null) return;
        try { clipRec.stop(); } catch (Exception e) { /* 너무 짧으면 실패한다 */ }
        try { clipRec.release(); } catch (Exception e) { /* 무시 */ }
        clipRec = null;
        if (clipTmp != null && clipTmp.exists() && !clipTmp.delete()) clipTmp.deleteOnExit();
        clipTmp = null;
    }

    // 목소리 이름으로 TTS 목소리를 고른다(없으면 기본 한국어)
    private void applyVoice(String name) {
        if (name != null && !name.isEmpty()) {
            try {
                Set<Voice> vs = tts.getVoices();
                if (vs != null) for (Voice v : vs) {
                    if (name.equals(v.getName())) {
                        tts.setVoice(v);
                        return;
                    }
                }
            } catch (Exception e) { /* 기본 목소리로 */ }
        }
        tts.setLanguage(Locale.KOREAN);
    }

    // 들어 보기로 바꾼 목소리를 평소 음성 안내용(기본)으로 되돌린다
    private void resetVoice() {
        if (!voiceChanged || tts == null) return;
        voiceChanged = false;
        try {
            tts.setPitch(1f);
            tts.setSpeechRate(1f);
            tts.setLanguage(Locale.KOREAN);
        } catch (Exception e) { /* 무시 */ }
    }

    private JSONObject chatReply(String say, boolean end, String kind) {
        JSONObject o = new JSONObject();
        safePut(o, "ok", true);
        safePut(o, "say", say);
        safePut(o, "end", end);
        safePut(o, "kind", kind);
        safePut(o, "summary", chat.summary());
        safePut(o, "urgent", chat.urgent);
        safePut(o, "callback", chat.callback);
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
            if (ttsReady && text != null) {
                resetVoice();
                tts.speak(text, TextToSpeech.QUEUE_FLUSH, null, "pinpoint");
            } else spoken();   // 음성 엔진이 없으면 바로 '끝남'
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
            final ArrayList<String> bias = biasNames();   // 연락처는 이 스레드에서 읽는다(화면이 멈추지 않게)
            runOnUiThread(() -> {
                if (listenId != null) reply(listenId, error("cancel"));
                listenId = id;
                Intent i = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
                i.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
                i.putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ko-KR");
                i.putExtra(RecognizerIntent.EXTRA_PROMPT, "말씀하세요 (예: 불 꺼 줘 · 엄마한테 전화해 줘)");
                i.putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3);
                if (Build.VERSION.SDK_INT >= 33 && bias != null && !bias.isEmpty()) {
                    i.putStringArrayListExtra(RecognizerIntent.EXTRA_BIASING_STRINGS, bias);   // 이 이름들 쪽으로 알아듣게
                }
                try {
                    startActivityForResult(i, REQ_SPEECH);
                } catch (ActivityNotFoundException e) {
                    listenId = null;
                    reply(id, error("이 폰에 음성 인식 앱(Google)이 없어요"));
                }
            });
        }

        // 음성 인식에 연락처 이름을 알려 줄지(웹 화면의 설정). 끄면 기억해 둔 이름도 버린다
        @JavascriptInterface
        public void listenBias(boolean on) {
            listenBias = on;
            if (!on) biasCache = null;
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

        // ---------- AI 전화 비서 ----------
        // 준비 상태(권한·접근성·음성 인식 시험·설정)
        @JavascriptInterface
        public String aiCallState() {
            return aiState().toString();
        }

        // 설정 저장(아는 항목만, 범위를 벗어난 값은 맞춰서)
        @JavascriptInterface
        public String aiCallSave(String json) {
            AiCall.saveSettings(MainActivity.this, json == null ? "{}" : json);
            return AiCall.settings(MainActivity.this).toString();
        }

        // 권한 묻기: 마이크 · 전화 상태 · 통화 기록(건 사람 번호) · 전화 받기/끊기 · 연락처 · 알림
        @JavascriptInterface
        public void aiCallPerms(final String id) {
            runOnUiThread(() -> {
                List<String> need = new ArrayList<>();
                for (String p : aiPermList()) if (!has(p)) need.add(p);
                if (need.isEmpty()) {
                    reply(id, aiState());
                    return;
                }
                if (aiPermId != null) reply(aiPermId, aiState());
                aiPermId = id;
                requestPermissions(need.toArray(new String[0]), REQ_AICALL);
            });
        }

        // 설정 화면 열기: a11y 접근성 · app 앱 정보(안드로이드 13+ '제한된 설정 허용')
        @JavascriptInterface
        public void aiCallOpen(final String what) {
            runOnUiThread(() -> {
                try {
                    Intent i = "app".equals(what)
                        ? new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", getPackageName(), null))
                        : new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS);
                    startActivity(i);
                } catch (Exception e) {
                    toast("설정 화면을 열지 못했어요. 설정 앱에서 직접 찾아 주세요");
                }
            });
        }

        // 이 폰의 한국어 목소리 목록: [{name, local}] (local: 인터넷 없이 되는 목소리)
        @JavascriptInterface
        public String aiCallVoices() {
            JSONArray out = new JSONArray();
            if (!ttsReady || tts == null) return out.toString();
            try {
                Set<Voice> vs = tts.getVoices();
                List<Voice> ko = new ArrayList<>();
                if (vs != null) for (Voice v : vs) {
                    Locale l = v.getLocale();
                    if (l != null && "ko".equals(l.getLanguage())) ko.add(v);
                }
                Collections.sort(ko, (a, b) -> a.getName().compareTo(b.getName()));
                for (Voice v : ko) {
                    JSONObject o = new JSONObject();
                    o.put("name", v.getName());
                    o.put("local", !v.isNetworkConnectionRequired());
                    o.put("quality", v.getQuality());
                    out.put(o);
                }
            } catch (Exception e) { /* 목록을 못 읽으면 기본 목소리만 */ }
            return out.toString();
        }

        // 목소리 들어 보기(고른 목소리·높낮이·빠르기)
        @JavascriptInterface
        public void aiCallPreview(final String text, final String voice, final double pitch, final double rate) {
            runOnUiThread(() -> {
                if (!ttsReady || tts == null) {
                    toast("음성 엔진이 아직 준비되지 않았어요");
                    return;
                }
                try {
                    voiceChanged = true;
                    applyVoice(voice);
                    tts.setPitch((float) Math.max(0.5, Math.min(2.0, pitch)));
                    tts.setSpeechRate((float) Math.max(0.5, Math.min(2.0, rate)));
                    String t = text == null ? "" : text.trim();
                    if (t.isEmpty()) t = "여보세요? 지금 전화를 대신 받은 AI 비서예요.";
                    // 통화 때와 똑같이 읽는다(전화번호는 한 자리씩, AI는 "에이아이")
                    tts.speak(CallBrain.speakable(t.length() > 300 ? t.substring(0, 300) : t), TextToSpeech.QUEUE_FLUSH, null, PREVIEW);
                } catch (Exception e) {
                    toast("이 목소리로 말하지 못했어요");
                }
            });
        }

        @JavascriptInterface
        public void aiCallPreviewStop() {
            runOnUiThread(() -> { if (tts != null) tts.stop(); });
        }

        // 통화 기록(최근 40개)
        @JavascriptInterface
        public String aiCallLog() {
            return AiCall.log(MainActivity.this).toString();
        }

        @JavascriptInterface
        public void aiCallClearLog() {
            AiCall.clearLog(MainActivity.this);
        }

        // 스팸으로 기억한 번호들 [{number, why, count, last, user, kind}]
        @JavascriptInterface
        public String aiCallSpamList() {
            return AiCall.spamList(MainActivity.this).toString();
        }

        // 통화 기록에서 '스팸이에요'(spam=true) · '스팸 아니에요'(false: 다시 의심하지 않음)
        @JavascriptInterface
        public String aiCallSpamMark(String number, boolean spam) {
            AiCall.markSpam(MainActivity.this, number, spam);
            return AiCall.spamList(MainActivity.this).toString();
        }

        @JavascriptInterface
        public String aiCallSpamForget(String number) {
            AiCall.forgetSpam(MainActivity.this, number);
            return AiCall.spamList(MainActivity.this).toString();
        }

        // 내 목소리로 녹음할 문장들과 녹음 여부
        @JavascriptInterface
        public String aiCallLines() {
            return AiCall.lines(MainActivity.this).toString();
        }

        // 문장 녹음 시작(폰 마이크 · 최대 20초). 결과: ok · permission · bad_line · error
        @JavascriptInterface
        public String aiCallRec(String line) {
            if (!AiCall.validLine(line)) return "bad_line";
            if (!has(Manifest.permission.RECORD_AUDIO)) return "permission";
            synchronized (MainActivity.this) {
                abortClipRec();
                File tmp = new File(AiCall.clipDir(MainActivity.this), line + ".rec");
                MediaRecorder r = null;
                try {
                    r = Build.VERSION.SDK_INT >= 31 ? new MediaRecorder(MainActivity.this) : new MediaRecorder();
                    r.setAudioSource(MediaRecorder.AudioSource.MIC);
                    r.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4);
                    r.setAudioEncoder(MediaRecorder.AudioEncoder.AAC);
                    r.setAudioChannels(1);
                    r.setAudioSamplingRate(44100);
                    r.setAudioEncodingBitRate(96000);
                    r.setMaxDuration(20000);
                    r.setOutputFile(tmp.getAbsolutePath());
                    r.prepare();
                    r.start();
                    clipRec = r;
                    clipLine = line;
                    clipTmp = tmp;
                    clipT0 = SystemClock.elapsedRealtime();
                    return "ok";
                } catch (Exception e) {
                    if (r != null) try { r.release(); } catch (Exception x) { /* 무시 */ }
                    if (tmp.exists() && !tmp.delete()) tmp.deleteOnExit();
                    return "error";
                }
            }
        }

        // 문장 녹음 끝: {ok, line, ms} 또는 {ok:false, error: short · fail · not_recording}
        @JavascriptInterface
        public String aiCallRecStop() {
            synchronized (MainActivity.this) {
                if (clipRec == null) return error("not_recording").toString();
                long ms = SystemClock.elapsedRealtime() - clipT0;
                boolean stopped = true;
                try { clipRec.stop(); } catch (Exception e) { stopped = false; }   // 너무 짧으면 실패한다
                try { clipRec.release(); } catch (Exception e) { /* 무시 */ }
                clipRec = null;
                File tmp = clipTmp, dst = AiCall.clip(MainActivity.this, clipLine);
                clipTmp = null;
                boolean ok = ms >= 600 && tmp != null && tmp.length() > 1000 && (stopped || ms >= 19500);
                if (ok) {
                    if (dst.exists() && !dst.delete()) ok = false;
                    else ok = tmp.renameTo(dst);
                }
                if (!ok && tmp != null && tmp.exists() && !tmp.delete()) tmp.deleteOnExit();
                JSONObject o = new JSONObject();
                safePut(o, "ok", ok);
                safePut(o, "line", clipLine);
                safePut(o, "ms", ms);
                if (!ok) safePut(o, "error", ms < 600 ? "short" : "fail");
                return o.toString();
            }
        }

        @JavascriptInterface
        public void aiCallClipDelete(String line) {
            if (!AiCall.validLine(line)) return;
            File f = AiCall.clip(MainActivity.this, line);
            if (f.exists() && !f.delete()) f.deleteOnExit();
        }

        // 소리로 대화 연습(접근성 서비스가 켜져 있어야 함): 전화 없이 폰 스피커·마이크로 AI와 말해 본다
        @JavascriptInterface
        public boolean aiCallPractice() {
            return CallAssistService.startPractice();
        }

        // 통화 중 음성 인식 연결 시험(안드로이드 13+)
        @JavascriptInterface
        public boolean aiCallSelfTest() {
            return CallAssistService.startSelfTest();
        }

        // AI를 멈춘다(통화는 끊지 않는다)
        @JavascriptInterface
        public void aiCallStop() {
            CallAssistService.stopAll();
        }

        // 지금 통화·연습·시험 상태(웹 화면이 0.7초마다 읽는다)
        @JavascriptInterface
        public String aiCallLive() {
            return AiCall.live;
        }

        // 글자로 대화 연습: start(이름) → 첫마디, say(말) → 대답, silence → 말이 없을 때 대답
        @JavascriptInterface
        public String aiCallChat(String cmd, String text) {
            synchronized (MainActivity.this) {
                JSONObject set = AiCall.settings(MainActivity.this);
                if ("start".equals(cmd) || chat == null) {
                    // text: 건 사람 이름, 또는 {"who": 이름, "as": unknown·voip·intl·known(스팸으로 기억한 번호)}
                    String who = text == null || text.trim().isEmpty() ? null : text.trim(), as = "unknown";
                    if (who != null && who.startsWith("{")) {
                        try {
                            JSONObject o = new JSONObject(who);
                            who = o.optString("who", "").trim();
                            if (who.isEmpty()) who = null;
                            as = o.optString("as", "unknown");
                        } catch (Exception e) { who = null; }
                    }
                    chat = new CallBrain(set.optString("owner"), set.optString("status"), who, false,
                        Calendar.getInstance().get(Calendar.HOUR_OF_DAY), System.nanoTime());
                    if (who != null) chat.setCaller(0, null, 0, true);   // 이름을 넣으면 연락처에 있는 사람
                    else if ("voip".equals(as)) chat.setCaller(1, null, 0, false);
                    else if ("intl".equals(as)) chat.setCaller(2, null, 0, false);
                    else if ("known".equals(as)) chat.setCaller(3, "광고", 1, false);
                    return chatReply(chat.greet(), false, "greet").toString();
                }
                if (chat.isEnded()) return chatReply("", true, "ended").toString();
                CallBrain.Reply r = "silence".equals(cmd) ? chat.silence() : chat.heard(text == null ? "" : text);
                return chatReply(r.say, r.end, r.kind).toString();
            }
        }
    }
}
EOF_JAVA

# >>> AI 전화 비서 코드(aicall/src에서 embed.py로 채움: 대화 규칙 CallBrain · 스팸 번호 수첩 SpamBook · 설정·기록 AiCall · 접근성 서비스 CallAssistService)
cat > "$A/app/src/main/java/com/pinpoint/radar/CallBrain.java" <<'EOF_BRAIN'
package com.pinpoint.radar;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Random;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * AI 전화 비서의 대화 규칙. 안드로이드와 상관없는 순수 자바라서 노트북에서 시험한다.
 * 첫마디에 AI 비서라고 밝히고 → 용건을 묻고 → 상대 말을 알아듣고(급함·전화 요청·다시 걸겠다·언제 되나·AI냐·용건·끝) →
 * 대답하고 → 몇 번 주고받은 뒤 인사하고 끊는다. 끝나면 주인에게 보여 줄 요약을 만든다.
 * 말투: 해요체, 한 번에 두세 문장, 같은 말은 한 통화에서 되풀이하지 않는다(사람은 "꼭 전해 드릴게요"만 네 번 하지 않는다).
 */
final class CallBrain {
    static final int MAX_TURNS = 4;   // 상대 말을 이만큼 들으면 인사하고 끊는다
    static final int MAX_EXCHANGES = 14;   // "네", "뭐라고요?"처럼 용건이 아닌 말까지 합쳐 이만큼 주고받으면 끊는다(끝없이 돌지 않게)

    static final class Reply {
        final String say;    // AI가 할 말(화면·기록용 글자. 소리로 읽을 때는 speakable()로 바꾼다)
        final boolean end;   // 이 말을 한 뒤 끊는다
        final String kind;   // 알아들은 뜻(기록용)
        final String line;   // 사람이 미리 녹음해 둔 목소리를 쓸 때 틀 문장 번호(LINES)

        Reply(String say, boolean end, String kind, String line) {
            this.say = say;
            this.end = end;
            this.kind = kind;
            this.line = line;
        }
    }

    /**
     * 사람이 직접 녹음해 둘 수 있는 문장들 {번호, 언제 쓰나, 대본}. 대본의 빈칸은 설정 값으로 바뀐다:
     * {because} "○○ 씨가 지금 회의 중이라,"(첫인사) · {intro} "저는 ○○ 대신 전화 받은 AI 비서예요."
     * {to_owner} "○○한테 "(이름이 없으면 빈칸) · {status} 지금 상황
     * 녹음해 둔 문장은 기계 목소리 대신 그 녹음을 튼다(녹음 문장에는 상대 말을 되짚는 부분이 없다).
     */
    static final String[][] LINES = {
        {"greet", "첫 인사", "여보세요? {because} AI 비서인 제가 대신 받았어요. 무슨 일로 전화하셨어요?"},
        {"message", "용건을 들은 뒤", "아, 네. 그대로 전해 드릴게요. 혹시 더 전하실 말씀 있으세요?"},
        {"urgent", "급하다고 할 때", "아이고, 급한 일이시군요. 지금 바로 {to_owner}급하다고 알릴게요. 혹시 더 전하실 말씀 있으세요?"},
        {"callback", "전화해 달라고 할 때", "네, 끝나는 대로 바로 전화드리라고 할게요. 혹시 더 전하실 말씀 있으세요?"},
        {"when", "언제 되냐고 물을 때", "{status} 끝나면 바로 연락드리라고 할게요. 혹시 더 전하실 말씀 있으세요?"},
        {"ai", "AI냐·누구냐고 물을 때, 잘 안 들린다고 할 때", "{intro} 전하실 말씀 있으시면 천천히 해 주세요."},
        {"hello", "인사·자기소개에", "아, 네 안녕하세요. 말씀하세요."},
        {"yes", "'네' 하고 기다릴 때·말을 이어 갈 때", "네, 말씀하세요."},
        {"again", "잘 못 들었을 때", "네? 한 번만 더 말씀해 주시겠어요?"},
        {"silence", "아무 말이 없을 때", "여보세요? 제 목소리 잘 들리세요? 용건 말씀해 주시면 돼요."},
        {"bye_msg", "용건을 듣고 끊을 때", "네, 말씀하신 거 꼭 전해 드릴게요. 좋은 하루 보내세요."},
        {"bye_urgent", "급한 전화를 끊을 때", "네, 지금 바로 전하고 연락드리라고 할게요. 그럼 이만 끊을게요."},
        {"bye_none", "용건 없이 끊을 때", "네, 전화 왔었다고 전해 드릴게요. 좋은 하루 보내세요."},
        {"later", "다시 건다고 할 때", "네, 다시 전화하신다고 전해 드릴게요. 좋은 하루 보내세요."},
        {"rec_greet", "첫 인사(녹음으로 받을 때)", "여보세요? {because} AI 비서인 제가 대신 받았어요. 용건을 말씀해 주시면 녹음해서 그대로 전해 드릴게요."},
        {"rec_switch", "말을 못 알아들었을 때", "죄송해요, 제가 말씀을 잘 못 알아들었어요. 용건을 한 번 더 말씀해 주시면 녹음해서 그대로 전해 드릴게요."},
        {"rec_done", "녹음을 받고 끊을 때", "네, 잘 들었어요. 그대로 전해 드릴게요. 좋은 하루 보내세요."},
        {"spam", "광고·스팸 전화를 끊을 때", "아, 그런 안내는 괜찮습니다. 앞으로 이 번호로는 연락 안 주셔도 돼요. 수고하세요."},
        {"scam", "사기가 의심될 때", "죄송한데요, 그런 일은 전화로는 처리 안 하세요. 이만 끊을게요."},
    };

    /** 녹음 대본: 빈칸을 채운 문장 */
    static String script(String line, String owner, String status) {
        for (String[] l : LINES) {
            if (!l[0].equals(line)) continue;
            String o = clean(owner);
            if ("greet".equals(line) || "rec_greet".equals(line)) {
                return greetText(o, coreOf(status), statusSay(o, status), null, "rec_greet".equals(line), "여보세요?", "무슨 일로 전화하셨어요?");
            }
            return l[2].replace("{intro}", intro(o)).replace("{to_owner}", toOwner(o)).replace("{status}", statusSay(o, status));
        }
        return "";
    }

    static final String DEFAULT_STATUS = "지금 전화를 받기 어려운 상황이라서요.";
    private static final String DEFAULT_CORE = "지금 전화를 받기 어려운 상황";

    /** "저는 ○○ 대신 전화 받은 AI 비서예요." · 이름이 없으면 "저는 이 전화를 대신 받은 AI 비서예요." */
    static String intro(String owner) {
        return owner.isEmpty() ? "저는 이 전화를 대신 받은 AI 비서예요." : "저는 " + owner + " 대신 전화 받은 AI 비서예요.";
    }

    /** "○○한테 " · 이름이 없으면 빈칸("지금 바로 급하다고 알릴게요") */
    static String toOwner(String owner) {
        return owner.isEmpty() ? "" : owner + "한테 ";
    }

    /** "민준 씨가 지금 회의 중이라" */
    static String because(String owner, String core) {
        return (owner.isEmpty() ? "" : owner + (hasBatchim(owner) ? "이 " : "가 ")) + core + "이라";
    }

    /** "민준 씨는 " */
    static String ownerTopic(String owner) {
        return owner.isEmpty() ? "" : owner + (hasBatchim(owner) ? "은 " : "는 ");
    }

    /**
     * 첫인사: "여보세요? (아, 어머님이시죠?) 민준 씨가 지금 회의 중이라, AI 비서인 제가 대신 받았어요. 무슨 일로 전화하셨어요?"
     * 상황을 문장으로 써 두어 '…라'로 못 바꾸면: "여보세요? 저는 민준 씨 대신 전화 받은 AI 비서예요. 민준 씨는 오늘 휴가예요. …"
     */
    static String greetText(String owner, String core, String statusSentence, String callName, boolean record, String hello, String ask) {
        StringBuilder b = new StringBuilder(hello);
        if (callName != null) b.append(" 아, ").append(callName);
        if (core != null) b.append(' ').append(because(owner, core)).append(", AI 비서인 제가 대신 받았어요.");
        else b.append(' ').append(intro(owner)).append(' ').append(statusSentence);
        if (record) b.append(" 용건을 말씀해 주시면 녹음해서 그대로 전해 드릴게요. 말씀 끝나시면 잠깐 기다려 주세요.");
        else b.append(' ').append(ask);
        return b.toString();
    }

    // 상황을 문장으로: "회의 중" → "지금 회의 중이라서요." · "수업" → "지금 수업 중이라서요." · "운전 중이에요" → "지금 운전 중이라서요."
    private static final Pattern STATUS_NOUN = Pattern.compile(
        "(중|회의|수업|운전|출장|근무|시험|미팅|운동|샤워|식사|작업|공부|예배|진료|면접|여행|촬영|수술|강의|발표|외근|야근|훈련|공연|상담)$");

    /** 상황의 줄기: "회의 중" → "지금 회의 중"(못 바꾸는 문장이면 null) */
    static String statusCore(String raw) {
        String s = clean(raw).replaceAll("[,.?!~\\s]+$", "");
        String t = s.replaceFirst("중\\s*(이에요|이예요|이야|입니다|이요|임|이라서요|이라서|이라)$", "중");
        if (t.isEmpty() || !STATUS_NOUN.matcher(t).find()) return null;
        if (!t.endsWith("중")) t = t + " 중";
        return t.startsWith("지금") ? t : "지금 " + t;
    }

    /** 첫인사·이유에 쓸 줄기: 비어 있으면 기본 상황, 문장이면 null */
    private static String coreOf(String raw) {
        return clean(raw).replaceAll("[,.?!~\\s]+$", "").isEmpty() ? DEFAULT_CORE : statusCore(raw);
    }

    static String normStatus(String raw) {
        String s = clean(raw).replaceAll("[,.?!~\\s]+$", "");
        if (s.isEmpty()) return "";
        String core = statusCore(s);
        return core != null ? core + "이라서요." : s + ".";
    }

    private static final Pattern SUBJECT_START = Pattern.compile("^(저|제가|나|내가|전|난|우리|그분|걔)\\s");

    /** 상황 문장: "지금 회의 중이라서요." · 직접 쓴 문장은 주인을 앞에 붙인다("민준 씨는 오늘 휴가예요.") */
    static String statusSay(String owner, String raw) {
        String st = normStatus(raw);
        if (st.isEmpty()) return DEFAULT_STATUS;
        if (statusCore(raw) != null || SUBJECT_START.matcher(st).find()) return st;
        if (owner.isEmpty()) return "전화 주인은 " + st;   // "지금 바빠요." 만으로는 AI가 바쁘다는 말로 들린다
        String base = owner.replaceAll("\\s*(씨|님|군|양)$", "").replace(" ", "");
        if (base.length() >= 2 && st.replace(" ", "").startsWith(base)) return st;
        return ownerTopic(owner) + st;
    }

    // 연락처 이름에서 부를 이름: 괄호 설명·기호를 빼고, 가게·회사 이름이나 한글이 아닌 이름은 부르지 않는다,
    // "해양대 김민수" → "김민수"(마지막 낱말), "우리 엄마" → "엄마", "김 교수님" → "김 교수님", "김민수님" → "김민수"
    private static final Pattern BUSINESS = Pattern.compile(
        "택배|배달|기사님?$|회사|은행|병원|의원|학교|고객|센터|사무실|부동산|대리점|가게|식당|카드|보험|통신|관리실|경비|학원|약국|매장|상담|공단|주민센터|[가-힣]+(청|과|팀|부|실)$");
    private static final Pattern RELATION = Pattern.compile("^(친구|선배|후배|동기|동창|룸메|룸메이트|짝꿍|베프|절친)$");
    private static final Pattern TITLE = Pattern.compile(
        "(선생님|교수님|사장님|대표님|팀장님|과장님|부장님|차장님|대리님|실장님|원장님|목사님|신부님|스님|이사님|회장님|코치님|감독님|작가님|선배님)$");

    static String callName(String raw) {
        String c = raw == null ? "" : raw.replaceAll("\\(.*?\\)|\\[.*?\\]|<.*?>", " ");
        c = clean(c).replaceAll("[,.?!~]", " ").replaceAll("\\s+", " ").trim();
        if (c.isEmpty()) return null;
        if (KIN.matcher(c).matches() || RELATION.matcher(c).matches()) return c;
        if (BUSINESS.matcher(c).find() || !c.matches("[가-힣 ]+")) return null;
        String[] parts = c.split(" ");
        String last = parts[parts.length - 1];
        if (KIN.matcher(last).matches() || RELATION.matcher(last).matches()) return last;
        if (TITLE.matcher(last).find()) {
            String two = parts.length >= 2 ? parts[parts.length - 2] + " " + last : last;
            return two.length() <= 8 ? two : last;
        }
        if (last.length() >= 3 && (last.endsWith("님") || last.endsWith("씨"))) last = last.substring(0, last.length() - 1);
        return last.length() >= 2 && last.length() <= 4 ? last : null;
    }

    private static final Pattern NOT_URGENT = Pattern.compile("급한\\s*(건|거|일은?|일)\\s*(아니|아냐|아님|아닌|아녜)|안\\s*급해|급하진\\s*않|급하지\\s*않|급할\\s*건\\s*없|급한\\s*거\\s*없");
    // 급함: 사람이 다치거나 아픈 말(강함)은 늘 급하고, "급해요·빨리"(약함)는 거래처 안내(청구·배송…)에서는 급한 전화로 보지 않는다.
    // '병원'·'사고'만으로는 급하지 않다("○○병원인데요", "지난번 사고 보험금 청구") — 병원에 있다·사고 났다·입원했다는 급하다
    private static final Pattern URGENT_STRONG = Pattern.compile(
        "응급|위급|다쳤|다친|쓰러|입원|실려\\s*(갔|가)|살려|도와\\s*줘|큰일|사고\\s*(났|나서|가\\s*났|당했|쳤)|병원에\\s*(있|실려|입원|갔|가셨|왔|와\\s*있)");
    private static final Pattern URGENT = Pattern.compile("급해|급한|급하|급히|당장|빨리\\s*(전화|연락|좀)");
    private static final Pattern LATER = Pattern.compile(
        "(다시|나중에|이따|이따가|좀\\s*있다가?)\\s*(전화|연락)\\s*(할게|할께|하겠|드릴게|드릴께|드리겠|할거|할 거)|다시\\s*걸게|다시\\s*걸께|나중에\\s*걸게|다시\\s*걸겠");
    private static final Pattern CALLBACK = Pattern.compile(
        "(전화|연락)\\s*(좀\\s*)?(해\\s*(줘|달|주|라|라고)|줘|주|달|부탁|바래|바란|하래|하라|드리|해요)|다시\\s*전화|콜백");
    private static final Pattern JUST = Pattern.compile("그냥\\s*(전화|했|걸었|해\\s*봤|연락)|별일\\s*(아니|아닌|아냐|없)|안부|전화\\s*(왔었다고|왔다고|했었다고|했다고)");
    private static final Pattern WHEN = Pattern.compile(
        "어디\\s*(야|에요|예요|있|니|세요|임|냐|갔|가셨|간|계)|뭐\\s*(해|하)|(언제|몇\\s*시에?)\\s*(쯤\\s*)?(끝나|와|돼|되|들어|올|통화|전화|연락|가능|시간)|끝나|바빠|바쁘"
        + "|통화\\s*(돼|되|가능)|왜\\s*안\\s*받|안\\s*받아|연락이?\\s*안\\s*(돼|되)|(계세요|계신가요|계십니까|계셔요|있나요|있니|있냐)\\s*\\??$");
    // 주인을 찾는 말: "민준이 있어요?"(음성 인식은 물음표를 빼먹는다) — 주인 이름이 들어 있을 때만
    private static final Pattern THERE = Pattern.compile("(있어|있어요|있어\\?|있어요\\?|좀\\s*받아|받아\\s*봐)\\s*\\??$");
    // "왜요?": 왜 대신 받았는지
    private static final Pattern WHY = Pattern.compile("^(왜|왜요|왜\\s*그래요|왜\\s*당신이|왜\\s*그쪽이)\\s*\\??$");
    // 되짚지 않을 말(욕설): 그대로 따라 하지 않는다
    private static final Pattern BAD = Pattern.compile("씨발|시발|씨바|ㅅㅂ|개새|병신|좆|존나|지랄|닥쳐|꺼져|엿\\s*먹");
    private static final String KIN_ALT = "엄마|아빠|어머니|아버지|어머님|아버님|할머니|할아버지|누나|언니|형|오빠|동생|여보|자기|이모|고모|삼촌|외삼촌|친구|선배|후배";
    // 자기소개: "응 엄마야", "나야", "저 김민수인데요", "나 민준이 친구야", "저 민준 씨 학교 동기인데요"
    private static final Pattern IAM = Pattern.compile(
        "^((응|어|네|예|그래)\\s*)?((나|저)\\s*(야|예요|에요|임|입니다|인데|인데요)?|((나|저)\\s+)?(" + KIN_ALT + ")\\s*(야|이야|예요|이에요|에요|입니다|인데|인데요)"
        + "|(나|저)\\s+[가-힣 ]{0,12}?(" + KIN_ALT + "|동기|동창)\\s*(야|이야|예요|이에요|에요|입니다|인데|인데요)"
        + "|저\\s+[가-힣]{1,10}\\s*(인데요|인데|입니다|이에요|예요|에요))$");
    private static final Pattern ASK_FOR = Pattern.compile("\\s*(줘|줘요|주세요|줄래|줄래요|주라|주시겠어요|주실래요)$");
    // AI냐는 물음은 셋으로 나눠 대답이 어긋나지 않게 한다("사람이세요?"에 "네, 저는 사람이 아니라…"는 앞뒤가 안 맞는다)
    // ICU(안드로이드 정규식)의 \b는 한글도 글자로 봐서 "ai야"가 안 걸리므로 영문자만 경계로 본다(email·wait는 걸리지 않게)
    private static final Pattern AIQ = Pattern.compile("(?<![a-z])a\\.?i\\.?(?![a-z])|에이\\s*아이|인공\\s*지능|로봇|기계|자동\\s*응답|ars|챗봇|음성\\s*비서");
    private static final Pattern HUMAN_Q = Pattern.compile("사람\\s*(이야|이에요|이세요|인가|이신가|이죠|이지|맞|이냐|이니|아니)|진짜\\s*사람|사람\\s*목소리");
    private static final Pattern WHO = Pattern.compile("누구\\s*(세요|야|예요|에요|신가요|시죠|신데|인데|시라고|폰|전화|번호|시)|누군데|누구냐|누구니|어디\\s*(시죠|세요\\?|신데)$");
    // "민준이 폰 아니에요?", "번호 맞죠?": 전화를 제대로 건 건지
    private static final Pattern RIGHT_PHONE = Pattern.compile("(폰|전화|핸드폰|휴대폰|번호)\\s*(아니|맞|이에요|이죠|이지|인가요|인가|이야)");
    private static final Pattern HELLO = Pattern.compile("^(네\\s*)?(여보세요|여보세여|안녕하세요|안녕|hello|hi|hey)(\\s*(여보세요|안녕하세요|hello|hi))?$");   // 영어 인사도
    // 인사 뒤에 말을 이어 할 때 인사는 떼고 뒷말을 알아듣는다: "여보세요 저 엄마인데요" → "저 엄마인데요"
    private static final Pattern HELLO_HEAD = Pattern.compile("^(네\\s*)?(여보세요|여보세여|안녕하세요|안녕|hello|hi)[\\s,.?!~]+(?=[가-힣a-zA-Z0-9])", Pattern.CASE_INSENSITIVE);
    private static final Pattern YES = Pattern.compile("^(네|예|응|어|음|웅|ㅇㅇ|있어|있어요|있습니다|네 있어요|하나 더|그리고)$");
    // "그래", "오케이": 더 있냐고 물은 뒤면 '없다', 아니면 맞장구
    private static final Pattern OK_WORD = Pattern.compile("^(그래|그래요|그래그래|오키|오케이)$");
    // "잠깐만요", "잠시만 기다려 주세요", "조금만 기다려 주세요": AI더러 기다리라는 말
    private static final Pattern WAIT = Pattern.compile(
        "^((아|어|네|예)\\s*)?(잠깐|잠시|조금)\\s*(만|만요)?\\s*(기다려\\s*(줘|주세요|줄래|주실래요|봐|봐요)?|요)?$|^기다려\\s*(줘|주세요|줄래|봐|봐요)?$");
    // 처음 한 말이 "택배인데요"처럼 누구인지 밝히는 말(물음말은 빼고)
    private static final Pattern SELF_INTRO = Pattern.compile(
        "^(?!.*(어디|뭐|언제|누구|왜|몇|무슨|아니|그거|이거|저거|괜찮|급한))((저|여기)\\s*)?[가-힣A-Za-z0-9]{1,8}(\\s[가-힣A-Za-z0-9]{1,8})?\\s*(인데요|입니다|이에요|예요|에요)$");
    private static final Pattern BYE = Pattern.compile("끊을게|끊어|이만\\s*(끊|갈)|들어가세요|수고하세요|안녕히");
    private static final Pattern THANKS = Pattern.compile("고마|감사|thank|땡큐");
    // 상대가 AI 말을 못 들었을 때: "뭐라고요?", "네?", "잘 안 들려요", "다시 말해 주세요"
    private static final Pattern REPEAT = Pattern.compile(
        "^(네|예|응|어|엥|음)\\s*\\?+$|^(뭐|뭐요|뭐야|뭐예요|뭐에요|네에|예에|네엥)\\s*\\?*$|뭐라고|뭐라구|뭐라는|뭐라셨|다시\\s*(한\\s*번\\s*)?(말|얘기)"
        + "|잘\\s*안\\s*들|안\\s*들려|못\\s*들었|목소리가\\s*(작|안)");
    // "우유 사 오라고 해 줘" → "우유 사 오라고요?"
    private static final Pattern TELL_SO = Pattern.compile(
        "^(.+?[가-힣]고)(만|도)?\\s*(좀\\s*)?(해|해요|해\\s*줘|해\\s*줘요|해\\s*주세요|해\\s*줄래|전해|전해\\s*줘|전해\\s*줘요|전해\\s*주세요|전해\\s*줄래|전해\\s*주실래요|말해\\s*줘|말해\\s*주세요|얘기해\\s*줘|얘기해\\s*주세요)$");
    // 묻는 말: 주인에게 하는 질문은 AI가 답할 수 없으니 그대로 전한다
    private static final Pattern QUESTION = Pattern.compile("\\?$|(냐|니|나요|까|까요)$");
    // 음성 인식은 띄어쓰기를 빼먹곤 한다: "그게다야", "없어요", "아니괜찮아요"
    private static final Pattern END_COMPACT = Pattern.compile(
        "^(아니|응|어|네|예)?(그게|이게)(다|전부)(야|예요|에요|입니다|임)?$|^(다|전부)(야|예요|에요|입니다)$"
        + "|^(아니|아니요|아뇨)?(없어|없어요|없습니다|없음|됐어|됐어요|됐습니다|괜찮아|괜찮아요|괜찮습니다|끝|끝이야|끝이에요|끝입니다"
        + "|이상|이상이야|이상이에요|이상입니다|그거면돼|그거면돼요|그거면됐어|그게다야|이게다야)$");
    private static final Pattern YES_REPEAT = Pattern.compile("^(네|예|응|어|음|넵|넹|웅)+$");   // "네네네"
    private static final Pattern MEANING = Pattern.compile("[가-힣a-zA-Z0-9]");                // "!!!", "ㅋㅋ"에는 없다
    private static final Pattern REC_Q = Pattern.compile("녹음\\s*(되|돼|하|중|해|이|도)|기록\\s*(되|돼|하)");
    private static final Pattern HUMAN = Pattern.compile(
        "(사람|본인|주인|그\\s*분|당사자|직접)\\s*(좀\\s*)?(바꿔|연결)|직접\\s*(통화|얘기|이야기|말)|바꿔\\s*(줘|주세요|줄래|주실)|통화\\s*(좀\\s*)?하게\\s*해"
        + "|바꿔(\\s*(봐|봐요|라|요))?\\s*$|(이랑|랑|하고|와|과)\\s*(직접\\s*)?통화\\s*(하고\\s*싶|할\\s*수|좀|하게|시켜|할래|가능)");
    // ---- 광고·스팸·사기 ----
    // 권유하는 말투(텔레마케팅): 이것만으로는 광고로 보지 않고, 상품 갈래 낱말과 함께 나오거나 번호가 수상할 때만
    private static final Pattern PITCH = Pattern.compile(
        "고객님|안내\\s*(드리|해\\s*드리|드립니다|차|전화)|상담\\s*(사|원|센터|드리)|상품|홍보|광고|프로모션|캠페인|이벤트|혜택|무료|당첨|사은품"
        + "|가입\\s*(하시|해\\s*드리|권유|가능)|할인|특가|선착순|한정|저희\\s*(회사|센터|은행|카드|보험)|본사");
    // 텔레마케터가 첫마디에 하는 말("안녕하세요 고객님", "OO센터 상담원입니다")
    private static final Pattern PITCH_OPEN = Pattern.compile("고객님|상담\\s*(사|원|센터)|저희\\s*(회사|센터|은행|카드|보험)|본사|안내\\s*(전화|차)");
    // 광고 갈래 {이름, 낱말}
    private static final String[][] SPAM_KINDS = {
        {"보험", "보험|보장\\s*분석|실손|리모델링|설계사|생명\\s*(보험|상담|에서)|화재\\s*(보험|상담|에서)|손해\\s*보험|손보|라이프\\s*(상담|에서)"},
        {"대출", "대출|저금리|금리|한도\\s*(조회|확인|상향)|대환|햇살론|정부\\s*지원\\s*자금|신용\\s*(등급|점수)\\s*(올|상향|관리)"},
        {"카드", "카드\\s*(발급|신청|혜택|연회비|한도|만들)|신용\\s*카드\\s*(발급|신청|혜택)"},
        {"통신", "요금제|인터넷\\s*(가입|변경|설치|약정)|결합\\s*(할인|상품)|번호\\s*이동|기기\\s*변경|통신사|현금\\s*(지원|사은)|휴대폰\\s*(교체|바꾸)"},
        {"투자", "주식|코인|비트\\s*코인|리딩|종목\\s*(추천|상담)|투자\\s*(정보|상담|기회|방)|수익률|원금\\s*보장"},
        {"분양", "분양|오피스텔|상가\\s*(분양|투자)|부동산\\s*투자|모델\\s*하우스|청약"},
        {"렌탈", "렌탈|렌털|정수기|안마\\s*의자|비데|공기\\s*청정기|무료\\s*(체험|점검|설치)"},
        {"설문", "설문|여론\\s*조사|만족도\\s*조사|리서치"},
        {"선거", "기호\\s*[0-9일이삼사오육칠팔구]+\\s*번|후보|선거\\s*(사무소|운동)|지지\\s*(부탁|해\\s*주)|한\\s*표"},
    };
    private static final Pattern[] SPAM_RX = new Pattern[SPAM_KINDS.length];
    static { for (int i = 0; i < SPAM_KINDS.length; i++) SPAM_RX[i] = Pattern.compile(SPAM_KINDS[i][1]); }
    // 이미 거래하는 곳의 안내(보험금 청구·배송·예약·결제)는 광고가 아니다: 끊지 않고 용건으로 듣는다
    private static final Pattern SERVICE = Pattern.compile(
        "보상|청구|접수|가입하신|계약하신|이용하신|결제|배송|예약|진료|납부|미납|본인\\s*확인|요청하신|신청하신|문의하신|주문하신");
    private static final Pattern POLL_ASK = Pattern.compile("조사|응답|참여|협조|잠시|안녕하십니까|부탁");
    private static final Pattern VOTE_ASK = Pattern.compile("부탁|지지|한\\s*표|안녕하십니까|인사");
    // 녹음된 광고(ARS): 사람이 아니니 말없이 끊는다
    private static final Pattern ROBOCALL = Pattern.compile(
        "본\\s*(전화|안내|방송)는|광고\\s*(전화|방송|안내)\\s*입니다|수신\\s*거부|(버튼|번)을?\\s*(눌러|누르)|자동\\s*안내\\s*(전화|입니다)|녹음된\\s*(안내|메시지)");
    // 보이스피싱: 기관을 사칭하며 계좌·명의를 말하거나, 사기에만 나오는 말(안전 계좌·원격 앱·인증번호 불러 달라)
    private static final Pattern AUTHORITY = Pattern.compile("검찰|지검|수사관|경찰청|사이버\\s*수사|금융\\s*감독원|금감원|금융\\s*위원회|국세청|법원|수사\\s*기관");
    private static final Pattern AUTH_ACT = Pattern.compile("계좌|명의|연루|사건|피해자|피의자|출석|동결|정지|이체|송금|인증|개인\\s*정보|통장|대출\\s*사기");
    private static final Pattern SCAM = Pattern.compile(
        "안전\\s*계좌|대포\\s*통장|명의\\s*(가\\s*)?도용|계좌\\s*(가\\s*)?(동결|정지)|범죄에\\s*연루|원격\\s*(앱|제어|지원)|팀\\s*뷰어|애니\\s*데스크"
        + "|문화\\s*상품권|기프트\\s*카드|핀\\s*번호|인증\\s*번호\\s*(좀|를|알려|불러)|비밀\\s*번호\\s*(좀|를|알려|불러)|보안\\s*카드");
    // 모르는 번호가 돈 얘기를 하면(가족 사칭 사기가 흔하다) 조심하라고 남긴다
    private static final Pattern MONEY = Pattern.compile("돈\\s*(좀|이)?\\s*(보내|부쳐|빌려|입금|넣어)|송금|이체|입금|계좌\\s*(번호|로|에)");
    private static final Pattern PHONE_NO = Pattern.compile("(0\\d{1,2})[\\s-]?(\\d{3,4})[\\s-]?(\\d{4})");
    private static final Pattern QUOTE_END = Pattern.compile("^(.+(냐|니|래|재|자|라|다|대|까)고)$");   // "몇 시냐고"
    // 말이 이어지는 끝("…바뀌어서요", "…인데요", "…그대로고요"): 사람은 "네네" 하고 기다린다("…다고요"처럼 힘줘 되묻는 말은 빼고)
    private static final Pattern CONTINUES = Pattern.compile("(어서요|아서요|해서요|여서요|라서요|는데요|은데요|인데요|던데요|거든요|잖아요|고요|구요)$");
    private static final Pattern QUOTE_YO = Pattern.compile("(다|라|냐|자|래|대|까)고요$");
    private static final Pattern FILLER = Pattern.compile(
        "^((아|어|음|네|예|응|그|저|저기|저기요|참|또|야|얘|그리고|그리고\\s*또|그러니까|그러니깐|그럼|그러면|근데|그런데|아무튼|있잖아|있잖아요|뭐냐|그게"
        + "|아\\s*그래|그래|그래요|그렇구나|그렇군요|아\\s*그렇구나|아\\s*진짜|진짜|여보세요)[\\s,.?!~]+)+");
    // 되짚을 때 상대가 말한 '나·내가'를 AI가 따라 하지 않는다("나 오늘 늦는다고 전해 줘" → "오늘 늦는다고요?")
    private static final Pattern SELF_SUBJ = Pattern.compile("^(나|난|내가|저|전|제가|우리|우리가)\\s+");
    private static final Pattern KIN = Pattern.compile(
        "^(엄마|아빠|어머니|아버지|어머님|아버님|할머니|할아버지|누나|언니|형|오빠|동생|여보|자기|이모|고모|삼촌|외삼촌|큰아빠|작은아빠|큰엄마|작은엄마)$");
    // 끝내자는 말: 이 낱말들로만 된 짧은 말이고, 그중에 '강한' 낱말(없어·됐어·고마워…)이 하나라도 있으면
    private static final Set<String> END_WORDS = new HashSet<>(Arrays.asList(
        "아니", "아니요", "아뇨", "아니야", "아니에요", "없어", "없어요", "없습니다", "없다", "됐어", "됐어요", "됐습니다", "됐다", "괜찮아", "괜찮아요",
        "괜찮습니다", "그게", "다", "다야", "다예요", "다에요", "그거면", "돼", "돼요", "그거야", "알겠어", "알겠어요", "알았어", "알았어요", "알겠습니다",
        "알았다", "알겠다", "알았습니다", "오케이", "ok", "ㅇㅋ", "고마워", "고마워요", "고맙다", "고맙습니다", "감사", "감사합니다", "감사해요", "감사요",
        "땡큐", "수고", "수고하세요", "수고해", "수고해요", "이만", "들어가세요", "들어가", "끊는다", "끊자", "끊을게", "끊을게요", "그래라", "이상",
        "이상이에요", "이상입니다", "그래", "그래그래", "네", "네네", "예", "예예", "응", "어", "음", "아", "이제", "별로", "더", "할", "말", "없고",
        "그럼", "그냥", "됐고", "끝", "끝이야", "끝이에요", "끝입니다", "이게", "다예요", "thank", "thanks", "you", "bye", "goodbye", "okay"));
    private static final Set<String> WEAK = new HashSet<>(Arrays.asList(
        "그게", "다", "돼", "돼요", "그래", "그래그래", "네", "네네", "예", "예예", "응", "어", "음", "아", "이제", "별로", "더", "할", "말", "그럼", "그냥", "이게", "you"));

    // 같은 통화 안에서 돌려 가며 쓰는 말(사람은 같은 말을 되풀이하지 않는다)
    private static final String[] ACK = {"아, 네.", "네네.", "네, 알겠어요.", "아, 그러시군요.", "네, 알겠습니다."};
    private static final String[] RELAY = {"꼭 전해 드릴게요.", "그대로 전해 드릴게요.", "잊지 않고 전해 드릴게요.", "그렇게 전해 드릴게요.", "메모해 뒀다가 전해 드릴게요."};

    private final String owner, status, core, callerName;
    private boolean record, keepsAudio = true;
    private final Random rnd;
    private final int hour;
    private String lastAi = "";
    private boolean waitingMore, ended, afterCont, saidBye;
    private int repeats, whens, asked, hellos, humans, yesStreak, againStreak, intros, aiAsks, recqs, iams, quietAsks, notUrgents, whys;
    private String lastNumber = "";
    private final Set<String> used = new HashSet<>();
    private String lastPick = "";

    final List<String[]> transcript = new ArrayList<>();   // {"ai" 또는 "caller", 말}
    final List<String> messages = new ArrayList<>();       // 상대가 남긴 용건
    boolean urgent, callback, later, askedAi, sales, phishing, money;
    String spamWhy;   // 광고·사기로 본 까닭("보험 광고", "보이스피싱 의심"…), 아니면 null
    // 걸려 온 번호의 성격(통화 서비스가 알려 준다): 0 보통 · 1 조금 수상(070·080·대표번호·숨긴 번호) · 2 수상(국제전화·같은 블록 스팸) · 3 스팸으로 기억한 번호
    private int risk;
    private String knownWhy;
    private int knownTimes;
    private boolean inContacts, pitchSeen;
    int turns, silences, exchanges;

    /**
     * @param owner      AI가 부를 주인 이름(예: "성진 씨"). 비어 있으면 이름 없이 말한다("저는 이 전화를 대신 받은 AI 비서예요")
     * @param status     지금 상황(예: "회의 중", "수업"). 비어 있으면 기본 문장
     * @param callerName 연락처에 저장된 건 상대 이름(모르면 null). 가게·회사 이름은 부르지 않는다
     * @param record     음성 인식이 안 될 때: 말을 알아듣지 않고 녹음만 받는다
     * @param hour       지금 시각(0~23, 끝인사에 쓴다)
     */
    CallBrain(String owner, String status, String callerName, boolean record, int hour, long seed) {
        this.owner = clean(owner);
        this.status = statusSay(this.owner, status);
        this.core = coreOf(status);
        this.callerName = callName(callerName);
        this.record = record;
        this.hour = hour;
        long z = seed + 0x9E3779B97F4A7C15L;   // 비슷한 씨앗(1, 2, 3…)도 고르게 흩는다(java.util.Random 첫 값은 씨앗이 비슷하면 거의 같다)
        z = (z ^ (z >>> 30)) * 0xBF58476D1CE4E5B9L;
        z = (z ^ (z >>> 27)) * 0x94D049BB133111EBL;
        this.rnd = new Random(z ^ (z >>> 31));
    }

    boolean isRecordMode() { return record; }

    boolean isEnded() { return ended; }

    String lastAi() { return lastAi; }

    /** 걸려 온 번호의 성격. 연락처에 있는 사람이면 광고로 끊지 않는다 */
    void setCaller(int risk, String knownWhy, int knownTimes, boolean inContacts) {
        this.risk = inContacts ? 0 : Math.max(0, Math.min(3, risk));
        this.knownWhy = inContacts ? null : knownWhy;
        this.knownTimes = inContacts ? 0 : knownTimes;
        this.inContacts = inContacts;
    }

    /** 상대 목소리를 파일로 남기는지(녹음되냐고 물으면 사실대로 말하려고) */
    void setKeepsAudio(boolean keeps) { keepsAudio = keeps; }

    /** 첫마디에 틀 녹음 문장 번호 */
    String greetLine() { return record ? "rec_greet" : "greet"; }

    /** 받자마자 하는 첫마디: AI 비서라고 밝히고 용건을 묻는다(녹음 방식이면 녹음해서 전한다고 말한다) */
    String greet() {
        if (knownWhy != null && !record) {   // 지난번에 광고였던 번호: 상황 설명 없이 짧게
            used.add("어떤 일이세요?");
            return ai(pick("여보세요?", "네, 여보세요?") + " AI 비서가 대신 받았어요. 어떤 일이세요?");
        }
        String ask = pick("무슨 일로 전화하셨어요?", "어떤 일로 전화하셨어요?");
        used.add(ask);
        String g = callerName == null ? null : greetName(callerName);
        if (core == null) intros++;   // 이 첫인사는 "저는 … AI 비서예요"로 소개한다
        return ai(greetText(owner, core, status, g, record, pick("여보세요?", "네, 여보세요?"), ask));
    }

    /** 상대가 한 말을 듣고 대답을 정한다 */
    Reply heard(String raw) {
        String text = clean(raw);
        if (text.isEmpty() || isEcho(text)) return silence();
        transcript.add(new String[]{"caller", text});
        silences = 0;
        if (++exchanges > MAX_EXCHANGES) return close(byeYes(), "end");
        if (!HELLO.matcher(text.toLowerCase(Locale.ROOT)).matches()) {   // "여보세요 저 엄마인데요" → "저 엄마인데요"
            String body = HELLO_HEAD.matcher(text).replaceFirst("").trim();
            if (!body.isEmpty()) text = body;
        }
        String low = text.toLowerCase(Locale.ROOT);
        String core1 = text.replaceAll("[^가-힣a-zA-Z0-9]", "");
        boolean wasWaiting = waitingMore, wasCont = afterCont;
        waitingMore = false;
        afterCont = false;

        boolean isLater = LATER.matcher(text).find();
        boolean isUrgent = !NOT_URGENT.matcher(text).find()
            && (URGENT_STRONG.matcher(text).find() || (URGENT.matcher(text).find() && !SERVICE.matcher(text).find()));
        boolean asksCall = CALLBACK.matcher(text).find() && !isLater;
        boolean wasUrgent = urgent;

        if (!MEANING.matcher(text).find() || core1.matches("[0-9]{1,6}")) return again();   // "!!!", "ㅋㅋ", "1"처럼 뜻을 알 수 없다
        if (WAIT.matcher(text).matches()) {   // "잠깐만요": 기다린다
            if (wasWaiting) waitingMore = true;
            return reply(fresh("네, 기다릴게요. 천천히 말씀하세요.", "네, 천천히 하세요. 기다릴게요."), false, "yes");
        }
        if (OK_WORD.matcher(text).matches() && (wasWaiting || wasCont)) return close(byeYes(), "end");   // "더 있으세요?" → "그래"
        if (YES.matcher(text).matches() || YES_REPEAT.matcher(text.replace(" ", "")).matches() || OK_WORD.matcher(text).matches()) {
            return yes(wasWaiting || wasCont);
        }
        turns++;
        if (!inContacts) {   // 광고·사기는 '급하다', '전화해 달라'는 말을 섞어도 급한 전화로 올리지 않는다
            if (ROBOCALL.matcher(text).find()) return robocall(text);
            if (SCAM.matcher(text).find() || (AUTHORITY.matcher(text).find() && AUTH_ACT.matcher(text).find())) return scam(text);
            String sk = spamKind(text);
            if (sk != null) return declineSpam(sk, text);
            if (text.length() <= 14 && PITCH_OPEN.matcher(text).find() && !SERVICE.matcher(text).find()) {   // "안녕하세요 고객님": 아직 무슨 일인지 모른다
                pitchSeen = true;
                turns--;
                return reply(fresh("네, 말씀하세요.", "네, 어떤 일이세요?"), false, "yes");
            }
        }
        if (asksCall) callback = true;
        if (isUrgent) urgent = true;
        if (!inContacts && MONEY.matcher(text).find()) {   // 모르는 번호의 돈 얘기: 전하기만 하고 직접 확인하라고 남긴다
            money = true;
            note(text);
            String who = owner.isEmpty() ? "" : owner + (hasBatchim(owner) ? "이" : "가") + " ";
            return more(fresh("아, 돈 관련된 건 제가 전해만 드릴 수 있어요.", "아, 돈 얘기는 제가 전해만 드릴게요.") + " " + who + "직접 확인하고 연락드리라고 할게요.", "money");
        }
        if (isUrgent) {
            note(text);
            if (wasUrgent) {   // 이미 급하다고 했으면 같은 말을 되풀이하지 않는다
                return more(asksCall ? "네, 바로 전화드리라고 같이 전할게요." : fresh("네, 그것도 같이 바로 전할게요.", "네, 그 내용도 바로 전할게요."),
                    asksCall ? "callback" : "message");
            }
            return more(fresh("아이고, 급한 일이시군요.", "아, 급한 일이시군요.") + " 지금 바로 " + toOwner(owner) + "급하다고 알릴게요.", "urgent");
        }
        if (isEnd(low) || BYE.matcher(text).find()) {
            saidBye = BYE.matcher(text).find();
            String base = byeYes();
            if (THANKS.matcher(low).find()) base += " " + fresh("감사합니다.", "전화 주셔서 감사합니다.");
            return close(base, "end");
        }
        if (isLater) {
            later = true;
            note(text);
            return close(fresh("네, 알겠어요.", "아, 네.") + " 다시 전화하신다고 전해 드릴게요.", "later");
        }
        if (REC_Q.matcher(text).find() && text.length() <= 24) {   // "녹음돼요?": 숨기지 않고 사실대로
            turns--;
            String what = keepsAudio || record ? "녹음하고 있어요." : "적어 두고 있어요.";
            if (recqs++ > 0) return reply("네, 아까 말씀드린 것처럼 " + what + " " + (record ? "용건 말씀해 주시면 돼요." : tellMe()), false, "recq");
            return reply("네, " + toOwner(owner) + "전해 드리려고 말씀하시는 내용을 " + what + " " + (record ? "용건 말씀해 주시면 돼요." : tellMe()), false, "recq");
        }
        if (HUMAN.matcher(text).find()) {   // "사람 바꿔 주세요": 직접 통화는 어렵다고 말하고 전화 요청으로 남긴다
            callback = true;
            note(text);
            if (humans++ > 0) return more(fresh("죄송해요, 지금은 정말 통화가 어려우세요. 대신 끝나는 대로 꼭 직접 전화드리라고 할게요.",
                "정말 죄송해요. 지금은 연결해 드릴 수가 없어서요. 꼭 직접 전화드리라고 할게요."), "callback");
            String who = owner.isEmpty() ? "" : owner + (hasBatchim(owner) ? "이" : "가") + " ";
            return more("지금은 " + who + "직접 통화하기 어려워서요. 끝나는 대로 직접 전화드리라고 할게요.", "callback");
        }
        if (NOT_URGENT.matcher(text).find()) {   // "급한 거 아니야"
            note(text);
            if (notUrgents++ > 0) return more("네, 급한 건 아니라고 같이 전해 드릴게요.", "just");
            return more("아 네, 급한 일은 아니시군요. " + calledSay(), "just");
        }
        if (text.length() <= 20 && REPEAT.matcher(text).find()) {   // AI 말을 못 들었다: 다시 소개하고 용건을 묻는다(두 번까지)
            turns--;
            if (repeats++ >= 2) return close("잘 안 들리시는 것 같아요. " + byeCore(), "repeat");
            if (repeats == 2) return reply("죄송해요, 좀 더 천천히 말씀드릴게요. " + introSay() + " " + tellMe(), false, "repeat");
            return reply(fresh("아, 잘 안 들리셨죠?", "아, 제 말이 잘 안 들리셨군요.") + " 다시 말씀드릴게요. " + introSay()
                + " 전하실 말씀 있으시면 천천히 말씀해 주세요.", false, "repeat");
        }
        if (WHY.matcher(text).matches()) {   // "왜요?": 왜 대신 받았는지 말한다
            turns--;
            String why = core != null ? because(owner, core) + " 제가 대신 받았어요." : status + " 그래서 제가 대신 받았어요.";
            if (whys++ > 0) why = "아까 말씀드린 것처럼 지금은 통화가 어려우셔서요.";
            return reply(why + " " + tellMe(), false, "when");
        }
        if (IAM.matcher(text).matches()) {   // 자기소개: 모르는 번호면 누구인지 알 수 있게 기록해 두고 용건을 듣는다
            if (callerName == null) note(text);
            if (iams++ > 0) return reply(fresh("네, 말씀하세요.", "네네, 말씀하세요."), false, "iam");
            String hi = honorIam(kinIn((callerName == null ? "" : callerName + " ") + text));
            return reply(hi != null ? "아, 네 " + hi + ". 말씀하세요." : fresh("아, 네 안녕하세요. 말씀하세요.", "아 네, 안녕하세요. 어떤 일이세요?"), false, "iam");
        }
        if (HELLO.matcher(low).matches()) {   // "여보세요": 첫인사를 못 들은 것 — 짧게 다시, 계속되면 소리가 안 가는 것
            hellos++;
            if (hellos >= 3) return close("잘 안 들리시는 것 같아요. " + byeCore(), "repeat");
            if (hellos == 2) return reply("네, 여보세요. 제 말 잘 들리세요?", false, "hello2");
            return reply("네, 여보세요. " + (owner.isEmpty() ? "전화를 대신 받은 AI 비서예요." : owner + " 대신 받은 AI 비서예요.") + " "
                + fresh("무슨 일로 전화하셨어요?", "어떤 일로 전화하셨어요?", "말씀하세요."), false, "hello");
        }
        if (callsOwner(text)) {   // "민준이니?": 아니라고 하고 왜 대신 받았는지
            String why = core != null ? ownerTopic(owner) + core + "이라 제가 대신 받았어요. 저는 AI 비서예요." : introSay() + " " + status;
            return reply("아니요, " + why + " " + tellMe(), false, "ai");
        }
        boolean human = HUMAN_Q.matcher(text).find(), aiq = AIQ.matcher(low).find(), who = WHO.matcher(text).find();
        boolean right = RIGHT_PHONE.matcher(text).find() && text.length() <= 20;
        if (human || aiq || who || right) {   // 묻는 말에 맞게: 사람이냐 → 아니요, AI냐 → 네, 누구냐 → 소개
            askedAi = true;
            aiAsks++;
            String tail = " " + tellMe();
            if (aiAsks >= 4) return reply("네, 맞아요." + tail, false, "ai");
            if (aiAsks == 3) {
                String a = human ? "아니요, 아까 말씀드린 것처럼 AI 비서예요." : "네, 아까 말씀드린 것처럼 저는 AI 비서예요.";
                return reply(a + tail, false, "ai");
            }
            if (aiAsks == 2) {
                String a = human ? "아니요, 사람은 아니고 AI 비서예요." : aiq ? "네, 정말 AI 비서예요." : "저는 AI 비서예요.";
                return reply(a + " " + fresh("하실 말씀 해 주시면 그대로 전해 드려요.", "용건 말씀해 주시면 전해 드릴게요."), false, "ai");
            }
            if (human) return reply("아니요, 저는 사람이 아니라 AI 비서예요. " + (owner.isEmpty() ? tellMe() : toOwner(owner) + "전하실 말씀 있으시면 해 주세요."), false, "ai");
            if (aiq) return reply("네, 맞아요. " + introSay() + tail, false, "ai");
            if (right && !who && !owner.isEmpty()) return reply("네, " + owner + " 전화 맞아요. 지금은 제가 대신 받은 AI 비서예요." + tail, false, "ai");
            return reply(introSay() + tail, false, "ai");
        }
        if (asksCall) {
            note(text);
            Matcher num = PHONE_NO.matcher(text);
            if (num.find()) return more(numberSaid(num, "전화드리라고"), "callback");
            if (urgent) return more("네, 바로 전화드리라고 같이 전할게요.", "callback");
            if (text.length() > 20) return more(fresh("네,", "아 네,") + " 말씀하신 내용이랑 연락 달라고 하신 거 같이 전해 드릴게요.", "callback");
            return more(fresh("네,", "아 네,") + " 끝나는 대로 바로 전화드리라고 할게요.", "callback");
        }
        if (JUST.matcher(text).find()) {
            note(text);
            return more(fresh("아 네,", "아, 그러시군요.") + " " + calledSay(), "just");
        }
        if (WHEN.matcher(text).find() || (mentionsOwner(text) && THERE.matcher(text).find())) {
            note(text);
            if (whens++ > 0) return more(fresh("정확히 언제 끝날지는 제가 알 수가 없어서요. 끝나는 대로 바로 연락드리라고 할게요.",
                "죄송해요, 저도 정확한 시간은 몰라서요. 끝나면 꼭 연락드리라고 할게요."), "when");
            return more(fresh("말씀드린 것처럼 ", "아, ") + status + " 끝나면 바로 연락드리라고 할게요.", "when");
        }
        if (turns == 1 && SELF_INTRO.matcher(text).matches()) {   // "택배인데요": 누구인지 적어 두고 용건을 듣는다
            if (callerName == null) note(text);
            if (iams++ > 0) return reply(fresh("네, 말씀하세요.", "네네, 말씀하세요."), false, "iam");
            return reply(fresh("아 네, 안녕하세요. 말씀하세요.", "네, 안녕하세요. 어떤 일이세요?"), false, "iam");
        }
        if (core1.length() <= 1 || (QUESTION.matcher(text).find() && text.length() <= 3) || (wasWaiting && text.length() <= 3)) {
            turns--;   // "아", "응?" 같은 아주 짧은 말: 다시 묻는다
            return again();
        }
        note(text);
        Matcher num = PHONE_NO.matcher(text);
        if (num.find() && text.length() <= 24) {   // 번호만 불러 준다: 연락받을 번호로 적는다
            callback = true;
            return more(numberSaid(num, "연락드리라고"), "callback");
        }
        String plain = text.replaceAll("[,.~?!\\s]+$", "");
        if (CONTINUES.matcher(plain).find() && !QUOTE_YO.matcher(plain).find() && !QUESTION.matcher(text).find()) {
            turns--;   // 말이 이어진다: 맞장구만 치고 기다린다(조용해지면 그때 정리한다)
            afterCont = true;
            return reply(fresh("네네.", "아, 네.", "네, 듣고 있어요.", "네, 말씀하세요."), false, "cont");
        }
        return more(echo(text), "message");
    }

    /** 아무 말도 안 들렸을 때 */
    Reply silence() {
        silences++;
        if (afterCont) {   // "…는데요" 하고 말이 끝났다: 들은 걸로 정리하고 더 있는지 묻는다
            afterCont = false;
            silences = 0;
            return more(fresh(ACK) + " 말씀하신 거 " + relayEnd(), "message");
        }
        if (waitingMore) {   // "더 전하실 말씀 있으세요?" 뒤의 침묵은 '없다'로 본다
            waitingMore = false;
            return close(byeYes(), "silence");
        }
        if (silences == 1) {
            if (quietAsks++ > 0) return reply(fresh("여보세요? 아직 계세요?", "여보세요? 제 말 들리세요?") + " " + tellMe(), false, "silence");
            return reply(turns == 0 ? "여보세요? 제 목소리 잘 들리세요? " + toOwner(owner) + "전하실 용건 말씀해 주시면 돼요."
                : "여보세요? 듣고 계세요? " + tellMe(), false, "silence");
        }
        return close(messages.isEmpty() ? "아무 말씀이 안 들리네요. " + byeCore() : byeYes(), "silence");
    }

    /** 사람 목소리는 들렸는데 글자로 바꾸지 못했을 때: 한 번 더 말해 달라고 한다 */
    Reply notUnderstood() {
        waitingMore = false;
        againStreak++;
        if (againStreak >= 3) return close(fresh("죄송해요, 계속 잘 안 들리네요.", "죄송해요, 제가 잘 못 알아듣겠어요.") + " " + byeCore(), "again");
        if (againStreak == 2) return reply("죄송해요, 이쪽에서는 소리가 좀 작게 들려요. 조금만 크게 말씀해 주시겠어요?", false, "again");
        return reply("네? 죄송해요, 잘 못 들었어요. 한 번만 더 말씀해 주시겠어요?", false, "again");
    }

    /** 통화 중에 음성 인식이 안 되는 걸 알았을 때: 녹음 방식으로 바꾸고 그 안내를 돌려준다 */
    String switchToRecord() {
        record = true;
        waitingMore = false;
        return ai("죄송해요, 제가 말씀을 잘 못 알아들었어요. 용건을 한 번 더 말씀해 주시면 녹음해서 그대로 전해 드릴게요.");
    }

    /** 녹음 방식: 녹음이 끝났을 때 하는 마지막 말 */
    Reply recordDone(boolean gotVoice) {
        if (gotVoice) messages.add("(음성 메시지)");
        return close(gotVoice ? "네, 잘 들었어요. 그대로 전해 드릴게요." : "잘 안 들렸어요. 전화 왔었다고 전해 드릴게요.", "record");
    }

    /** 주인에게 보여 줄 한 줄 요약 */
    String summary() {
        StringBuilder b = new StringBuilder();
        if (phishing) b.append("[사기 의심] ");
        if (money) b.append("[돈 얘기] ");
        if (urgent) b.append("[급함] ");
        if (sales) b.append("[광고] ");
        if (callback) b.append("[전화 요청] ");
        if (later) b.append("[다시 건대요] ");
        List<String> said = new ArrayList<>();
        for (String m : messages) if (!"(음성 메시지)".equals(m)) said.add(m);
        if (!said.isEmpty()) b.append(String.join(" / ", said));
        else if (messages.contains("(음성 메시지)")) b.append("음성 메시지를 남겼어요");
        else b.append("용건은 말하지 않았어요");
        String s = b.toString().trim();
        return s.length() > 240 ? s.substring(0, 239) + "…" : s;
    }

    /**
     * 기계 목소리로 읽기 좋게 바꾼 말(화면·기록에는 원래 글자를 쓴다):
     * 전화번호는 한 자리씩 끊어서("010-1234-5678" → "공일공, 일이삼사, 오육칠팔"), "AI"는 "에이아이", 물결표는 뺀다.
     */
    static String speakable(String s) {
        if (s == null) return "";
        Matcher m = PHONE_NO.matcher(s);
        StringBuffer b = new StringBuffer();
        while (m.find()) {
            m.appendReplacement(b, Matcher.quoteReplacement(digitWords(m.group(1)) + ", " + digitWords(m.group(2)) + ", " + digitWords(m.group(3))));
        }
        m.appendTail(b);
        return b.toString().replaceAll("(?<![A-Za-z])AI(?![A-Za-z])", "에이아이").replace("~", "").replaceAll("\\s+", " ").trim();
    }

    private static final String[] DIGIT = {"공", "일", "이", "삼", "사", "오", "육", "칠", "팔", "구"};

    private static String digitWords(String d) {
        StringBuilder o = new StringBuilder();
        for (char c : d.toCharArray()) if (c >= '0' && c <= '9') o.append(DIGIT[c - '0']);
        return o.toString();
    }

    /** 번호를 되읽어 준다. 같은 번호를 또 불러 주면 "그 번호 맞게 적어 뒀어요" */
    private String numberSaid(Matcher num, String verb) {
        String p = phone(num);
        if (p.equals(lastNumber)) return "네, 그 번호 맞게 적어 뒀어요.";
        lastNumber = p;
        return "네, " + p + ", 이 번호로 " + verb + " 할게요.";
    }

    private static String phone(Matcher num) {
        return num.group(1) + "-" + num.group(2) + "-" + num.group(3);
    }

    /**
     * 방금 들은 말이 AI 자기 목소리가 마이크로 다시 들어온 것인지. 듣기는 AI 말이 끝난 뒤에 시작하므로 메아리는 보통 AI 말의 '끝자락'이다:
     *  - AI 말 끝자락에 그대로 있는 토막(5자 이상), 또는
     *  - 12자 넘는 긴 말이 두 글자 묶음 70% 넘게 겹치고, 70% 넘는 글자가 AI 말과 4자 이상 이어서 같은 순서로 똑같을 때
     *    ("AI"가 "에이아이"로 바뀌는 정도는 메아리로 본다).
     * 숫자는 빼고 비교한다(상대가 AI가 불러 준 번호를 따라 읽는 일이 많다). "여보세요 민준 씨"처럼 AI 첫마디의 앞부분과 겹치는
     * 짧은 상대 말은 메아리로 보지 않는다.
     */
    boolean isEcho(String heard) {
        String h = letters(heard), l = letters(lastAi);
        if (h.length() < 5 || l.isEmpty()) return false;
        if (h.length() > 160) h = h.substring(0, 160);
        if (l.substring(Math.max(0, l.length() - (h.length() + 8))).contains(h)) return true;
        if (h.length() < 12) return false;
        Set<String> a = bigrams(h), b = bigrams(l);
        int same = 0;
        for (String g : a) if (b.contains(g)) same++;
        return same >= a.size() * 0.7 && covered(h, l) >= h.length() * 0.7;
    }

    private static String letters(String s) {   // 한글·영문만(숫자·기호·띄어쓰기는 뺀다)
        return s == null ? "" : s.replaceAll("[^가-힣a-zA-Z]", "").toLowerCase(Locale.ROOT);
    }

    /**
     * h의 글자 가운데 l과 4자 이상 이어서 똑같은 토막에 든 글자 수. 메아리는 AI 말의 순서를 따르므로
     * 토막은 l에서 앞 토막보다 뒤에 있어야 한다("여보세요 여보세요"는 인사의 "여보세요" 하나로만 센다).
     */
    private static int covered(String h, String l) {
        int n = 0, i = 0, from = 0;
        while (i < h.length()) {
            int k = 0, at = -1;
            while (i + k < h.length()) {
                int f = l.indexOf(h.substring(i, i + k + 1), from);
                if (f < 0) break;
                at = f;
                k++;
            }
            if (k >= 4) { n += k; from = at + k; i += k; } else i++;
        }
        return n;
    }

    // ---------- 도구 ----------
    /**
     * 들은 용건을 되짚는 말(사람처럼, 상대 말을 통째로 읊지 않는다):
     * "우유 사 오라고 해 줘" → "아, 우유 사 오라고요? 네, 꼭 전해 드릴게요."
     * "나 오늘 늦는다고 전해 줘" → "아, 오늘 늦는다고요? …"(상대의 '나'는 따라 하지 않는다)
     * "내일 비 온대" → "아, 내일 비 온대요? 네, 그렇게 전해 드릴게요."
     * "밥은 먹었어?" → "아, 그건 제가 대신 답을 드리기가 어려워서요. 물어보신 거 그대로 전해 드릴게요."
     * "문 앞에 두고 갈게요" → "아, 그러시군요. 메모해 뒀다가 전해 드릴게요."
     */
    private String echo(String text) {
        String t = text.replaceAll("[,.~\\s]+$", "");
        if (BAD.matcher(t).find()) return fresh(ACK) + " " + relayEnd();
        boolean q = QUESTION.matcher(t).find();
        String plain = FILLER.matcher(t.replaceAll("[?!\\s]+$", "")).replaceFirst("").trim();   // "음 그러니까 …" 같은 군말은 빼고
        if (plain.isEmpty()) plain = t.replaceAll("[?!\\s]+$", "");
        if (plain.length() > 30) return fresh("네, 메모해 뒀어요.", "네네, 다 적어 뒀어요.", "아, 네, 잘 들었어요.") + " " + relayEnd("그렇게 전해 드릴게요.");
        String[] parts = plain.split("(?<=[.?!])\\s+");   // 여러 문장이면 마지막 문장(부탁은 보통 끝에 온다)만 되짚는다
        String lastPart = parts[parts.length - 1].replaceAll("[.?!]+$", "").trim();
        String lp = FILLER.matcher(lastPart).replaceFirst("").trim();
        if (!lp.isEmpty()) lastPart = lp;
        String quoted = dropOwnerTo(SELF_SUBJ.matcher(lastPart).replaceFirst("").trim()).trim();
        if (quoted.isEmpty()) quoted = lastPart.isEmpty() ? plain : lastPart;
        Matcher m = TELL_SO.matcher(quoted);
        if (m.matches()) return confirm(m.group(1) + "요?") + " " + sure();
        m = QUOTE_END.matcher(quoted.replaceAll("요$", ""));
        if (m.matches()) return confirm(m.group(1) + "요?") + " " + sure();
        if (ASK_FOR.matcher(quoted).find()) {
            String base = ASK_FOR.matcher(quoted).replaceFirst("").trim();
            if (!base.isEmpty()) return confirm(base + " 달라고요?") + " " + sure();
        }
        if (q) {
            return fresh("아, 그건 제가 대신 답을 드리기가 어려워서요.", "아, 그건 제가 답해 드릴 수가 없어서요.", "아, 그건 제가 알 수가 없어서요.")
                + " 물어보신 거 " + relayEnd("그렇게 전해 드릴게요.");
        }
        if (quoted.length() <= 20 && hearsay(quoted)) return confirm(quoted.replaceAll("요$", "") + "요?") + " " + sure();
        return fresh(ACK) + " " + fresh("말씀하신 거 ", "") + relayEnd();
    }

    /** 자기소개: 처음엔 또박또박, 다시 할 때는 말을 바꿔서(같은 문장을 되풀이하면 기계 같다) */
    private String introSay() {
        if (intros++ == 0) return intro(owner);
        if (owner.isEmpty()) return fresh("저는 AI 비서고요, 이 전화를 대신 받았어요.", "저는 이 전화를 받은 AI 비서예요.");
        return fresh("저는 AI 비서고요, " + owner + " 대신 전화를 받았어요.", owner + " 대신 전화 받은 AI 비서예요.");
    }

    private String confirm(String s) { return fresh("아, ", "") + s; }   // 쉼표가 있어야 기계 목소리도 "아," 뒤에서 쉰다

    private String sure() { return fresh("네, 꼭 전해 드릴게요.", "네, 그렇게 전해 드릴게요.", "네, 그대로 전할게요.", "네, 알겠어요, 전해 드릴게요."); }

    /** "전화 왔었다고 전해 드릴게요"(돌려 가며) */
    private String calledSay() { return fresh("전화 왔었다고 전해 드릴게요.", "전화하셨다고 꼭 전할게요.", "연락 왔었다고 전해 드릴게요."); }

    /** "말씀하세요"류 끝말(같은 말을 되풀이하지 않게 돌려 쓴다) */
    private String tellMe() {
        return fresh("전하실 말씀 있으시면 해 주세요.", "하실 말씀 있으시면 해 주세요.", "용건 말씀해 주시면 전해 드릴게요.", "말씀 남겨 주시면 전해 드릴게요.");
    }

    /** "민준이한테 내일 과제 보내 달라고" → "내일 과제 보내 달라고"(주인에게 전하는 말이니 '민준이한테'는 빼도 된다) */
    private String dropOwnerTo(String s) {
        String out = s;
        for (String n : ownerNames()) {
            String q = Pattern.quote(n);
            String t = out.replaceFirst("^" + q + "\\s*(아|야|씨|님)\\s+", "");                                   // "민준아 나 늦는다고…"
            t = SELF_SUBJ.matcher(t).replaceFirst("");
            t = t.replaceAll("(^|\\s)" + q + "\\s*(이|씨|님)?\\s*(한테|에게|더러|보고)\\s+", "$1").trim();   // "…민준이한테 과제…"
            if (!t.isEmpty()) out = t;
        }
        return out;
    }

    /** "내일 비 온대", "엄마가 일찍 오래"처럼 남의 말을 전하는 끝(…ㄴ대·…래) */
    private static boolean hearsay(String s) {
        String t = s.replaceAll("요$", "");
        if (t.length() < 3) return false;
        char last = t.charAt(t.length() - 1), prev = t.charAt(t.length() - 2);
        if (last == '대') return jong(prev) == 4 || "었았였했있없겠갔왔봤됐졌".indexOf(prev) >= 0;   // 온대·간대·한대·는대·했대
        if (last == '래') return "하오가보주사자으라".indexOf(prev) >= 0;                          // 하래·오래·가래·먹으래
        return false;
    }

    private static int jong(char c) { return c >= 0xAC00 && c <= 0xD7A3 ? (c - 0xAC00) % 28 : -1; }

    /** 첫인사에서 상대를 부르는 말: 엄마 → "어머님이시죠?", 누나 → "민준 씨 누나분이시죠?", 김민수 → "김민수 님이시죠?" (여보·자기는 null) */
    private String greetName(String name) {
        String of = owner.isEmpty() ? "" : owner + " ";
        String h;
        if (KIN.matcher(name).matches()) {
            h = honor(name);
            if (h == null) {
                switch (name) {
                    case "큰아빠": h = "큰아버님"; break;
                    case "작은아빠": h = "작은아버님"; break;
                    case "큰엄마": h = "큰어머님"; break;
                    case "작은엄마": h = "작은어머님"; break;
                    case "이모": case "고모": h = name + "님"; break;
                    case "삼촌": case "외삼촌": h = name; break;
                    case "형": h = of + "형님"; break;
                    case "누나": case "언니": case "오빠": case "동생": h = of + name + "분"; break;
                    default: return null;
                }
            }
        } else if (RELATION.matcher(name).matches()) {
            switch (name) {
                case "선배": h = of + "선배님"; break;
                case "베프": case "절친": case "짝꿍": h = of + "친구분"; break;
                case "룸메": h = of + "룸메이트분"; break;
                default: h = of + name + "분";
            }
        } else if (TITLE.matcher(name).find()) {
            h = name;
        } else {
            return name + " 님이시죠?";
        }
        return h + (hasBatchim(h) ? "이시죠?" : "시죠?");
    }

    /** 주인 이름(“민준 씨” → 민준, “김민준” → 김민준·민준) */
    private List<String> ownerNames() {
        List<String> out = new ArrayList<>();
        String base = owner.replaceAll("\\s*(씨|님|군|양)$", "").replace(" ", "");
        if (base.length() >= 2 && base.matches("[가-힣]+")) {
            out.add(base);
            if (base.length() == 3) out.add(base.substring(1));
        }
        return out;
    }

    /** 말 속에 주인 이름이 있나 */
    private boolean mentionsOwner(String t) {
        String c = t.replace(" ", "");
        for (String n : ownerNames()) if (c.contains(n)) return true;
        return false;
    }

    private static final String CALL_SUFFIX = "(아|야|이|이니|이야|이냐|이지|이죠|이에요|이세요|씨|님|씨예요|씨에요|씨세요|씨죠|씨지|씨니|님이세요|님이시죠)?";

    /** 주인 이름만 부른 말: "민준아", "민준이니?", "민준 씨?" */
    private boolean callsOwner(String t) {
        String c = t.replaceAll("[\\s,.?!~]", "");
        for (String n : ownerNames()) if (c.matches(Pattern.quote(n) + CALL_SUFFIX)) return true;
        return false;
    }

    private static final Pattern KIN_IN = Pattern.compile(KIN_ALT);

    /** 말 속의 가족 호칭(없으면 null) */
    private static String kinIn(String s) {
        Matcher m = KIN_IN.matcher(s == null ? "" : s);
        return m.find() ? m.group() : null;
    }

    /** 가족 호칭 → AI가 부를 높임말(엄마 → 어머님). 형·누나처럼 높임말이 어색하면 null */
    private static String honor(String kin) {
        if (kin == null) return null;
        switch (kin) {
            case "엄마": case "어머니": case "어머님": return "어머님";
            case "아빠": case "아버지": case "아버님": return "아버님";
            case "할머니": return "할머님";
            case "할아버지": return "할아버님";
            default: return null;
        }
    }

    /** 자기소개를 받았을 때 부르는 말: "아, 네 어머님." · "아, 네 형님." */
    private static String honorIam(String kin) {
        String h = honor(kin);
        if (h != null || kin == null) return h;
        switch (kin) {
            case "형": return "형님";
            case "이모": case "고모": return kin + "님";
            case "삼촌": case "외삼촌": return kin;
            default: return null;
        }
    }

    private static boolean isEnd(String low) {
        String t = low.replaceAll("[,.?!~]", " ").trim();
        if (t.isEmpty() || t.length() > 24) return false;
        if (END_COMPACT.matcher(t.replace(" ", "")).matches()) return true;
        boolean strong = false;
        for (String w : t.split("\\s+")) {
            if (!END_WORDS.contains(w)) return false;
            if (!WEAK.contains(w)) strong = true;
        }
        return strong;
    }

    private void note(String t) {   // 요약에 남길 용건(앞의 군말은 뗀다)
        String p = FILLER.matcher(t).replaceFirst("").trim();
        messages.add(p.isEmpty() ? t : p);
    }

    /** "네"·"응" 맞장구: 말을 기다린다. 용건 없이 맞장구만 이어지면 소리가 안 가는 것으로 보고 정리한다 */
    private Reply yes(boolean waiting) {
        yesStreak++;
        if (yesStreak >= 4) return close("잘 안 되는 것 같네요. " + byeCore(), "end");
        if (yesStreak == 3) return reply("여보세요? 혹시 제 말 들리세요? 들리시면 용건을 말씀해 주세요.", false, "hello2");
        if (waiting) waitingMore = true;   // 더 있냐고 물은 뒤의 "네": 이어서 조용하면 그때 인사하고 끊는다
        if (yesStreak == 2) return reply("네, 듣고 있어요. 편하게 말씀하세요.", false, "yes");
        return reply(fresh("네, 말씀하세요.", "네, 편하게 말씀하세요."), false, "yes");
    }

    /**
     * 광고 갈래를 찾는다(못 찾으면 null). 상품 낱말 + 권유 말투가 함께 있어야 광고로 본다.
     * 번호가 수상하면(070·국제전화 등) 더 적은 단서로, 스팸으로 기억한 번호면 낱말 하나로도 본다.
     * 이미 거래하는 곳의 안내(청구·배송·예약…)는 광고로 보지 않는다.
     */
    private String spamKind(String text) {
        boolean pitch = pitchSeen || PITCH.matcher(text).find();
        boolean service = SERVICE.matcher(text).find();
        for (int i = 0; i < SPAM_KINDS.length; i++) {
            Matcher m = SPAM_RX[i].matcher(text);
            int hits = 0;
            while (m.find()) hits++;
            if (hits == 0) continue;
            String k = SPAM_KINDS[i][0];
            if ("설문".equals(k)) { if (POLL_ASK.matcher(text).find() || risk >= 1) return k; continue; }
            if ("선거".equals(k)) { if (VOTE_ASK.matcher(text).find()) return k; continue; }
            if (service && risk < 3) continue;
            if (pitch || risk >= 3 || (risk >= 1 && hits >= 2)) return k;
        }
        if (!service) {
            Matcher m = PITCH.matcher(text);
            int p = 0;
            while (m.find()) p++;
            if (p >= 3 || (p >= 2 && risk >= 1) || (p >= 1 && risk >= 3)) return "광고";   // "고객님 이벤트에 당첨되셨습니다"
        }
        return null;
    }

    private static String spamLabel(String kind) {
        switch (kind) {
            case "설문": return "설문 조사";
            case "선거": return "선거 운동";
            case "광고": return "광고";
            default: return kind + " 광고";
        }
    }

    /** 광고·안내 전화: 사람처럼 짧고 분명하게 거절하고, 번호를 명단에서 빼 달라고 한 뒤 끊는다 */
    private Reply declineSpam(String kind, String text) {
        sales = true;
        spamWhy = knownWhy != null && "광고".equals(kind) ? knownWhy : spamLabel(kind);   // 지난번에 '보험 광고'였으면 그 까닭을 이어 쓴다
        note(text);
        String opener;
        if (knownWhy != null) opener = fresh("아, 지난번에도 이 번호로 연락 주셨던 것 같은데요.", "아, 전에도 이 번호로 안내 주셨죠?");
        else switch (kind) {
            case "보험": opener = fresh("아, 보험 안내시군요.", "아, 보험 쪽 전화시군요."); break;
            case "대출": opener = fresh("아, 대출 안내시군요.", "아, 대출 쪽 전화시군요."); break;
            case "카드": opener = "아, 카드 안내시군요."; break;
            case "통신": opener = fresh("아, 통신사 안내시군요.", "아, 요금제 안내시군요."); break;
            case "투자": opener = "아, 투자 안내시군요."; break;
            case "분양": opener = "아, 분양 안내시군요."; break;
            case "렌탈": opener = "아, 렌탈 안내시군요."; break;
            case "설문": opener = "아, 설문 조사시군요."; break;
            case "선거": opener = "아, 네. 선거 운동 전화시군요."; break;
            default: opener = fresh("아, 광고 전화시군요.", "아, 안내 전화시군요.");
        }
        String no, stop;
        if ("설문".equals(kind)) {
            no = fresh("죄송한데 지금은 응답이 어려워요.", "죄송한데 설문은 괜찮습니다.");
            stop = "";
        } else if ("선거".equals(kind)) {   // 정치 쪽은 어느 편도 들지 않고 짧게
            no = "잘 들었습니다.";
            stop = "";
        } else {
            no = fresh("저희는 괜찮습니다.", "죄송한데 필요 없으세요.", "괜찮습니다, 관심 없으세요.");
            stop = " " + fresh("앞으로 이 번호로는 연락 안 주셔도 돼요.", "이 번호는 연락 목록에서 빼 주세요.", "다음부터는 연락 안 주셨으면 해요.");
        }
        ended = true;
        waitingMore = false;
        return reply(opener + " " + no + stop + " 수고하세요.", true, "sales");
    }

    /** 녹음된 광고(ARS): 말하지 않고 끊는다 */
    private Reply robocall(String text) {
        sales = true;
        spamWhy = "자동 녹음 광고";
        note(text);
        ended = true;
        waitingMore = false;
        return new Reply("", true, "robocall", null);
    }

    /** 보이스피싱 의심: 아무것도 묻거나 답하지 않고, 짧게 끊는다 */
    private Reply scam(String text) {
        phishing = true;
        spamWhy = "보이스피싱 의심";
        note(text);
        ended = true;
        waitingMore = false;
        return reply(fresh("아, 죄송한데요. 그런 일은 전화로는 처리 안 하세요.", "죄송한데요, 그런 건 전화로는 안 하세요.") + " 이만 끊을게요.", true, "phishing");
    }

    /** 무슨 말인지 모를 때: 두 번까지 다시 묻고, 세 번째면 정리한다 */
    private Reply again() {
        againStreak++;
        if (againStreak >= 3) return close(fresh("죄송해요, 계속 잘 안 들리네요.", "죄송해요, 제가 잘 못 알아듣겠어요.") + " " + byeCore(), "again");
        if (againStreak == 2) return reply("죄송해요, 잘 못 알아들었어요. 조금만 천천히 다시 말씀해 주시겠어요?", false, "again");
        return reply(fresh("네? 한 번만 더 말씀해 주시겠어요?", "네? 다시 한번 말씀해 주시겠어요?", "죄송해요, 다시 한번만 말씀해 주세요."), false, "again");
    }

    /** 끝인사 앞부분: 들은 게 없으면 "전화 왔었다고…", 있으면 "말씀하신 거 …"(앞에서 쓴 말과 겹치지 않게) */
    private String byeCore() {
        if (messages.isEmpty() && !callback) return fresh("전화 왔었다고 전해 드릴게요.", "전화하셨다고 꼭 전해 드릴게요.");
        return fresh("그럼 말씀하신 거 ", "말씀하신 거 ", "말씀하신 내용 ") + relayEnd("그렇게 전해 드릴게요.", "메모해 뒀다가 전해 드릴게요.");
    }

    /** 대답 맨 앞에 올 때: "네, …" */
    private String byeYes() { return "네, " + byeCore(); }

    /** "꼭 전해 드릴게요." 같은 끝말을 돌려 가며(뺄 것을 주면 그건 빼고) */
    private String relayEnd(String... except) {
        List<String> ok = new ArrayList<>(Arrays.asList(RELAY));
        ok.removeAll(Arrays.asList(except));
        return fresh(ok.toArray(new String[0]));
    }

    /** 더 있냐고 묻기: 처음에는 또박또박, 두 번째부터는 짧게(사람처럼) */
    private String askMore() {
        asked++;
        if (asked == 1) return fresh("혹시 더 전하실 말씀 있으세요?", "더 전하실 말씀 있으세요?");
        if (asked == 2) return fresh("또 있으세요?", "다른 건 없으세요?", "또 전하실 거 있으세요?");
        return fresh("더 있으세요?", "그 밖에 또 있으세요?", "다른 건요?");
    }

    private Reply more(String base, String kind) {   // 대답 + "더 전하실 말씀 있으세요?" (말을 충분히 들었으면 인사하고 끊기)
        if (turns >= MAX_TURNS) return close(base, kind);
        waitingMore = true;
        return reply(base + " " + askMore(), false, kind);
    }

    private Reply close(String base, String kind) {
        ended = true;
        waitingMore = false;
        afterCont = false;
        if (urgent && !"record".equals(kind)) {   // 급한 전화에 "좋은 밤 되세요"는 어색하다
            String b = base;
            if (!b.contains("연락드리라고") && !b.contains("전화드리라고")) b += " " + fresh("바로 연락드리라고 할게요.", "최대한 빨리 연락드리라고 할게요.");
            return reply(b + " " + (b.contains("그럼") ? "이만 끊을게요." : fresh("그럼 이만 끊을게요.", "이만 끊을게요.")), true, kind);
        }
        return reply(base + " " + goodbye(), true, kind);
    }

    private Reply reply(String say, boolean end, String kind) {
        if (!"yes".equals(kind) && !"hello2".equals(kind)) yesStreak = 0;
        if (!"again".equals(kind)) againStreak = 0;
        return new Reply(ai(say), end, kind, lineFor(kind, end));
    }

    private String lineFor(String kind, boolean end) {   // 대답 종류 → 녹음 문장 번호
        if ("robocall".equals(kind)) return null;
        if (end) {
            if ("sales".equals(kind)) return "spam";
            if ("phishing".equals(kind)) return "scam";
            if ("later".equals(kind)) return "later";
            if ("record".equals(kind)) return messages.contains("(음성 메시지)") ? "rec_done" : "bye_none";
            if (urgent) return "bye_urgent";
            return messages.isEmpty() && !callback ? "bye_none" : "bye_msg";
        }
        switch (kind) {
            case "urgent": case "callback": case "when": case "ai": case "yes": case "again": case "silence": return kind;
            case "repeat": return "ai";
            case "cont": return "yes";
            case "hello2": return "silence";
            case "recq": return null;   // 녹음 질문에 맞는 녹음 문장은 없다: 기계 목소리로 사실대로 말한다
            case "hello": case "iam": return "hello";
            default: return "message";   // message, just
        }
    }

    private String ai(String say) {
        lastAi = say;
        transcript.add(new String[]{"ai", say});
        return say;
    }

    /** 끝인사(시간대에 맞게, 상대가 먼저 "들어가세요" 하면 그대로 받는다) */
    private String goodbye() {
        if (saidBye) return "들어가세요.";
        if (hour >= 5 && hour < 11) return fresh("좋은 하루 보내세요.", "오늘 하루도 잘 보내세요.");
        if (hour >= 11 && hour < 17) return fresh("좋은 오후 보내세요.", "남은 하루 잘 보내세요.");
        if (hour >= 17 && hour < 22) return fresh("편안한 저녁 되세요.", "좋은 저녁 보내세요.");
        return fresh("편안한 밤 되세요.", "편히 쉬세요.");
    }

    private String pick(String... options) {
        return options[rnd.nextInt(options.length)];
    }

    /** 이 통화에서 아직 안 쓴 말 가운데 하나(다 썼으면 바로 앞에 쓴 말만 피한다) */
    private String fresh(String... options) {
        List<String> left = new ArrayList<>();
        for (String o : options) if (!used.contains(o)) left.add(o);
        if (left.isEmpty()) for (String o : options) if (!o.equals(lastPick)) left.add(o);
        if (left.isEmpty()) left.add(options[0]);
        String p = left.get(rnd.nextInt(left.size()));
        used.add(p);
        lastPick = p;
        return p;
    }

    static String clean(String s) {   // 기호·이모지를 빼고 띄어쓰기를 하나로
        if (s == null) return "";
        return s.replaceAll("[^가-힣ㄱ-ㅎㅏ-ㅣa-zA-Z0-9 ,.?!~]", " ").replaceAll("\\s+", " ").trim();
    }

    static boolean hasBatchim(String w) {
        if (w == null || w.isEmpty()) return false;
        char c = w.charAt(w.length() - 1);
        return c >= 0xAC00 && c <= 0xD7A3 && (c - 0xAC00) % 28 != 0;
    }

    private static Set<String> bigrams(String s) {
        String t = s == null ? "" : s.replaceAll("[^가-힣a-zA-Z0-9]", "");
        Set<String> out = new HashSet<>();
        for (int i = 0; i + 1 < t.length(); i++) out.add(t.substring(i, i + 2));
        return out;
    }
}
EOF_BRAIN
cat > "$A/app/src/main/java/com/pinpoint/radar/SpamBook.java" <<'EOF_SPAM'
package com.pinpoint.radar;

import java.util.ArrayList;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;

/**
 * 스팸 번호 수첩(안드로이드와 상관없는 순수 자바라 노트북에서 시험한다).
 *  - 번호의 성격을 본다: 070 인터넷 전화 · 080 · 15xx 대표번호 · 050 안심번호 · 국제전화 · 숨긴 번호
 *  - 광고·보이스피싱으로 끝난 번호, 짧게 울리고 끊는 '원링', 받자마자 말없이 끊는 번호를 기억한다
 *  - 070·일반 전화는 같은 블록(앞자리)에서 스팸이 여러 번 오면 그 블록의 다른 번호도 의심한다
 *  - 주인이 '스팸 아님'으로 표시한 번호와 연락처에 있는 번호는 의심하지 않는다
 * 저장은 한 줄에 하나: "S|번호|까닭|횟수|마지막 시각|주인이 표시(1/0)" · "O|번호" · "H|번호|원링 수|말없이 끊은 수|마지막 시각"
 */
final class SpamBook {
    static final int KEEP = 300, KEEP_OK = 300, KEEP_HINTS = 200;
    static final String ONE_RING = "원링(전화 유도)", SILENT = "말없이 끊는 전화", BY_USER = "직접 스팸으로 표시";

    static final class Entry {
        final String number;
        String why;
        int count;
        long last;
        boolean user;

        Entry(String number, String why, int count, long last, boolean user) {
            this.number = number;
            this.why = why;
            this.count = count;
            this.last = last;
            this.user = user;
        }
    }

    private final LinkedHashMap<String, Entry> spam = new LinkedHashMap<>();     // 오래된 것부터(맨 뒤가 가장 최근)
    private final LinkedHashSet<String> ok = new LinkedHashSet<>();
    private final LinkedHashMap<String, long[]> hints = new LinkedHashMap<>();   // {원링, 말없이 끊김, 마지막 시각}

    static SpamBook parse(String text) {
        SpamBook b = new SpamBook();
        if (text == null) return b;
        for (String line : text.split("\n")) {
            String[] p = line.split("\\|", -1);
            try {
                if (p.length >= 6 && "S".equals(p[0])) {
                    String n = norm(p[1]);
                    if (!n.isEmpty()) b.spam.put(n, new Entry(n, cleanWhy(p[2]), Math.max(1, Integer.parseInt(p[3])), Long.parseLong(p[4]), "1".equals(p[5])));
                } else if (p.length >= 2 && "O".equals(p[0])) {
                    String n = norm(p[1]);
                    if (!n.isEmpty()) b.ok.add(n);
                } else if (p.length >= 5 && "H".equals(p[0])) {
                    String n = norm(p[1]);
                    if (!n.isEmpty()) b.hints.put(n, new long[]{Long.parseLong(p[2]), Long.parseLong(p[3]), Long.parseLong(p[4])});
                }
            } catch (RuntimeException e) { /* 망가진 줄은 건너뛴다 */ }
        }
        b.trim();
        return b;
    }

    String dump() {
        StringBuilder s = new StringBuilder();
        for (Entry e : spam.values()) {
            s.append("S|").append(e.number).append('|').append(e.why).append('|').append(e.count).append('|').append(e.last).append('|').append(e.user ? "1" : "0").append('\n');
        }
        for (String n : ok) s.append("O|").append(n).append('\n');
        for (Map.Entry<String, long[]> h : hints.entrySet()) {
            long[] v = h.getValue();
            s.append("H|").append(h.getKey()).append('|').append(v[0]).append('|').append(v[1]).append('|').append(v[2]).append('\n');
        }
        return s.toString();
    }

    /** 숫자만 남긴다. "+82 10-1234-5678"·"0082…"는 "010…"으로, 다른 나라 번호는 앞에 "+"를 남긴다 */
    static String norm(String raw) {
        if (raw == null) return "";
        String t = raw.trim();
        String d = t.replaceAll("[^0-9]", "");
        if (d.isEmpty() || d.length() > 20) return "";
        if (t.startsWith("+")) return d.startsWith("82") ? "0" + d.substring(2).replaceFirst("^0", "") : "+" + d;
        if (d.startsWith("0082")) return "0" + d.substring(4).replaceFirst("^0", "");
        if (d.startsWith("00") && d.length() > 8) return "+" + d.substring(2);   // 001·002·006… 국제 전화 접속 번호로 걸려 온 번호
        return d;
    }

    /** 번호 종류: hidden · intl · voip(070) · free(080) · safe(050) · rep(15xx 대표번호) · mobile · landline · short · other */
    static String kind(String raw) {
        String n = norm(raw);
        if (n.isEmpty()) return "hidden";
        if (n.startsWith("+")) return "intl";
        if (n.startsWith("070")) return "voip";
        if (n.startsWith("080")) return "free";
        if (n.startsWith("050")) return "safe";
        if (n.matches("1[5-9]\\d{6}")) return "rep";
        if (n.matches("01[016789]\\d{7,8}")) return "mobile";
        if (n.matches("0(2|[3-6][1-5])\\d{7,8}")) return "landline";
        if (n.length() <= 6) return "short";
        return "other";
    }

    static String kindLabel(String kind) {
        switch (kind) {
            case "hidden": return "발신번호 없음";
            case "intl": return "국제전화";
            case "voip": return "인터넷 전화(070)";
            case "free": return "080 번호";
            case "safe": return "안심번호(050)";
            case "rep": return "대표번호";
            case "mobile": return "휴대폰";
            case "landline": return "일반 전화";
            case "short": return "짧은 번호";
            default: return "";
        }
    }

    /** 같은 블록(앞자리): 070-XXXX, 지역 번호 국번, 050X-XXXX. 휴대폰·대표번호·국제전화는 번호 하나하나로만 본다 */
    static String prefix(String n) {
        if (n == null) return null;
        if (n.startsWith("070") && n.length() == 11) return n.substring(0, 7);
        if (n.matches("0(2|[3-6][1-5])\\d{7,8}")) return n.substring(0, n.length() - 4);
        if (n.startsWith("050") && n.length() >= 11) return n.substring(0, n.length() - 4);
        return null;
    }

    Entry get(String raw) {
        return spam.get(norm(raw));
    }

    boolean isOk(String raw) {
        return ok.contains(norm(raw));
    }

    /** 같은 블록에서 스팸으로 기억한 다른 번호 수 */
    int prefixHits(String raw) {
        String n = norm(raw), p = prefix(n);
        if (p == null) return 0;
        int hits = 0;
        for (String k : spam.keySet()) if (!k.equals(n) && k.startsWith(p) && k.length() == n.length()) hits++;
        return hits;
    }

    /**
     * 이 번호가 얼마나 수상한지: 0 보통 · 1 조금(070·080·대표번호·숨긴 번호·같은 블록 스팸 1개·원링/말없이 끊은 적)
     * · 2 수상(국제전화·같은 블록 스팸 2개 이상) · 3 스팸으로 기억한 번호. 연락처·'스팸 아님' 번호는 0
     */
    int risk(String raw, boolean inContacts) {
        String n = norm(raw);
        if (inContacts || (!n.isEmpty() && ok.contains(n))) return 0;
        if (spam.containsKey(n)) return 3;
        String k = kind(raw);
        int hits = prefixHits(n);
        if ("intl".equals(k) || hits >= 2) return 2;
        long[] h = hints.get(n);
        if ("voip".equals(k) || "free".equals(k) || "rep".equals(k) || "hidden".equals(k) || hits == 1 || (h != null && h[0] + h[1] >= 1)) return 1;
        return 0;
    }

    /** 스팸으로 기억한다(이미 있으면 횟수를 늘리고 까닭을 새로 쓴다) */
    void remember(String raw, String why, boolean byUser, long now) {
        String n = norm(raw);
        if (n.isEmpty()) return;
        ok.remove(n);
        hints.remove(n);
        Entry e = spam.remove(n);
        String w = cleanWhy(why);
        if (e == null) e = new Entry(n, w.isEmpty() ? (byUser ? BY_USER : "광고") : w, 0, now, byUser);
        e.count++;
        e.last = now;
        if (!w.isEmpty() && !(byUser && !e.why.isEmpty() && !BY_USER.equals(e.why))) e.why = w;   // 주인이 표시해도 원래 까닭(보험 광고…)은 남긴다
        if (byUser) e.user = true;
        spam.put(n, e);
        trim();
    }

    /** 기억에서 지운다(다시 의심할 수는 있다) */
    void forget(String raw) {
        String n = norm(raw);
        spam.remove(n);
        hints.remove(n);
    }

    /** 주인이 '스팸 아님'으로 표시: 기억에서 지우고 다시는 의심하지 않는다 */
    void markOk(String raw) {
        String n = norm(raw);
        if (n.isEmpty()) return;
        forget(n);
        ok.remove(n);
        ok.add(n);
        trim();
    }

    void unmarkOk(String raw) {
        ok.remove(norm(raw));
    }

    /**
     * 수상한 낌새를 적는다: "onering"(짧게 울리고 끊김) · "silent"(받자마자 말없이 끊김).
     * 같은 번호에서 두 번이면 스팸으로 기억하고 그 까닭을 돌려준다(아니면 null)
     */
    String hint(String raw, String type, long now) {
        String n = norm(raw);
        if (n.isEmpty() || ok.contains(n) || spam.containsKey(n)) return null;
        long[] h = hints.remove(n);
        if (h == null) h = new long[3];
        if ("onering".equals(type)) h[0]++;
        else h[1]++;
        h[2] = now;
        hints.put(n, h);
        trim();
        String why = h[0] >= 2 ? ONE_RING : h[1] >= 2 ? SILENT : null;
        if (why != null) remember(n, why, false, now);
        return why;
    }

    /** 기억한 번호들(가장 최근 것부터) */
    List<Entry> list() {
        List<Entry> out = new ArrayList<>(spam.values());
        java.util.Collections.reverse(out);
        return out;
    }

    int size() { return spam.size(); }

    private void trim() {
        for (Iterator<String> it = spam.keySet().iterator(); spam.size() > KEEP && it.hasNext(); ) { it.next(); it.remove(); }
        for (Iterator<String> it = ok.iterator(); ok.size() > KEEP_OK && it.hasNext(); ) { it.next(); it.remove(); }
        for (Iterator<String> it = hints.keySet().iterator(); hints.size() > KEEP_HINTS && it.hasNext(); ) { it.next(); it.remove(); }
    }

    private static String cleanWhy(String w) {
        String t = w == null ? "" : w.replaceAll("[|\\r\\n]", " ").replaceAll("\\s+", " ").trim();
        return t.length() > 20 ? t.substring(0, 20) : t;
    }
}
EOF_SPAM
cat > "$A/app/src/main/java/com/pinpoint/radar/AiCall.java" <<'EOF_AICALL'
package com.pinpoint.radar;

import android.content.Context;
import android.content.SharedPreferences;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.HashSet;
import java.util.Iterator;
import java.util.Set;

/** AI 전화 비서: 설정 · 통화 기록 · 녹음 파일 · WAV 도구. 통화 서비스와 앱 화면이 함께 쓴다. */
final class AiCall {
    static final String PREFS = "aicall";
    static final String TEST_TEXT = "저녁 먹고 들어오는지 물어봐 주세요";   // 음성 인식 연결 시험 문장
    static volatile String live = "{}";   // 지금 통화·연습 상태(앱 화면이 0.7초마다 읽는다)

    private AiCall() { }

    static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    // ---------- 설정 ----------
    static JSONObject defaults() {
        JSONObject o = new JSONObject();
        put(o, "on", false);          // AI가 대신 받기
        put(o, "wait", 10);           // 이만큼(초) 안 받으면 대신 받는다
        put(o, "who", "all");         // all 모든 전화 · contacts 연락처에 있는 사람만 · unknown 모르는 번호만
        put(o, "owner", "");          // AI가 부를 주인 이름
        put(o, "status", "");         // 지금 상황 문장
        put(o, "voice", "");          // 목소리(TTS 음성 이름, 비면 기본)
        put(o, "pitch", 1.0);
        put(o, "rate", 1.0);
        put(o, "out", "call");        // AI 목소리를 내보낼 소리 종류: call 통화 · media 미디어
        put(o, "useClips", true);     // 녹음해 둔 사람 목소리 쓰기
        put(o, "maxSec", 150);        // 통화가 이보다 길면 인사하고 끊기
        put(o, "keepAudio", true);    // 상대 목소리를 통화 기록에 남기기(녹음으로 받은 통화는 항상 남김)
        put(o, "src", "rec");         // 통화 중 듣는 방식: rec 음성 인식용 · mic 일반 마이크 · raw 가공 안 한 소리
        put(o, "spamAct", "ai");      // 스팸으로 기억한 번호가 다시 오면: ai AI가 짧게 거절 · reject 받지 않고 끊기 · ignore 울리게 두기
        return o;
    }

    static JSONObject settings(Context c) {
        JSONObject d = defaults();
        try {
            String s = prefs(c).getString("settings", null);
            if (s != null) copyKnown(new JSONObject(s), d);
        } catch (Exception e) { /* 망가진 설정은 기본값으로 */ }
        return sanitize(d);
    }

    static void saveSettings(Context c, String json) {
        try {
            JSONObject d = settings(c);
            copyKnown(new JSONObject(json), d);
            prefs(c).edit().putString("settings", sanitize(d).toString()).apply();
        } catch (Exception e) { /* 잘못된 값은 저장하지 않는다 */ }
    }

    private static void copyKnown(JSONObject from, JSONObject to) throws Exception {
        Iterator<String> it = from.keys();
        while (it.hasNext()) {
            String k = it.next();
            if (to.has(k)) to.put(k, from.get(k));
        }
    }

    private static JSONObject sanitize(JSONObject o) {
        put(o, "on", o.optBoolean("on", false));
        put(o, "wait", clamp(o.optInt("wait", 10), 3, 40));
        String who = o.optString("who", "all");
        put(o, "who", "contacts".equals(who) || "unknown".equals(who) ? who : "all");
        put(o, "owner", cut(o.optString("owner", ""), 20));
        put(o, "status", cut(o.optString("status", ""), 60));
        put(o, "voice", cut(o.optString("voice", ""), 160));
        put(o, "pitch", clampD(o.optDouble("pitch", 1.0), 0.5, 2.0));
        put(o, "rate", clampD(o.optDouble("rate", 1.0), 0.5, 2.0));
        put(o, "out", "media".equals(o.optString("out", "call")) ? "media" : "call");
        put(o, "useClips", o.optBoolean("useClips", true));
        put(o, "maxSec", clamp(o.optInt("maxSec", 150), 40, 300));
        put(o, "keepAudio", o.optBoolean("keepAudio", true));
        String src = o.optString("src", "rec");
        put(o, "src", "mic".equals(src) || "raw".equals(src) ? src : "rec");
        String act = o.optString("spamAct", "ai");
        put(o, "spamAct", "reject".equals(act) || "ignore".equals(act) ? act : "ai");
        return o;
    }

    // ---------- 통화 기록(최근 40개) ----------
    static JSONArray log(Context c) {
        try {
            return new JSONArray(prefs(c).getString("log", "[]"));
        } catch (Exception e) {
            return new JSONArray();
        }
    }

    static final int KEEP_LOG = 40, KEEP_AUDIO = 15;   // 기록은 40통, 상대 목소리 녹음은 최근 15통만(한 통에 최대 4MB쯤)

    static synchronized void addLog(Context c, JSONObject rec) {
        JSONArray old = log(c), out = new JSONArray();
        out.put(rec);
        for (int i = 0; i < old.length(); i++) {
            JSONObject o = old.optJSONObject(i);
            if (o == null) continue;
            if (out.length() >= KEEP_LOG) { deleteFiles(c, o); continue; }
            JSONArray a = o.optJSONArray("audio");
            if (out.length() >= KEEP_AUDIO && a != null && a.length() > 0) {   // 오래된 통화는 글만 남기고 녹음 파일은 지운다
                deleteFiles(c, o);
                put(o, "audio", new JSONArray());
                put(o, "audioDropped", true);
            }
            out.put(o);
        }
        prefs(c).edit().putString("log", out.toString()).apply();
    }

    static synchronized void clearLog(Context c) {
        JSONArray old = log(c);
        for (int i = 0; i < old.length(); i++) {
            JSONObject o = old.optJSONObject(i);
            if (o != null) deleteFiles(c, o);
        }
        prefs(c).edit().remove("log").apply();
    }

    private static void deleteFiles(Context c, JSONObject rec) {
        JSONArray a = rec.optJSONArray("audio");
        if (a == null) return;
        for (int i = 0; i < a.length(); i++) {
            String n = a.optString(i);
            if (validName(n)) {
                File f = new File(dir(c), n);
                if (f.isFile() && !f.delete()) f.deleteOnExit();
            }
        }
    }

    // ---------- 스팸 번호 수첩(SpamBook을 설정 저장소에 글로 남긴다) ----------
    static synchronized SpamBook spamBook(Context c) {
        return SpamBook.parse(prefs(c).getString("spam", ""));
    }

    private static void saveSpam(Context c, SpamBook b) {
        prefs(c).edit().putString("spam", b.dump()).apply();
    }

    /** 광고·사기로 끝난 번호를 기억한다(통화 서비스) */
    static synchronized void rememberSpam(Context c, String number, String why) {
        SpamBook b = spamBook(c);
        b.remember(number, why, false, System.currentTimeMillis());
        saveSpam(c, b);
    }

    /** 원링·말없이 끊김 낌새를 적는다. 두 번째면 스팸으로 기억하고 그 까닭을 돌려준다 */
    static synchronized String spamHint(Context c, String number, String type) {
        SpamBook b = spamBook(c);
        String why = b.hint(number, type, System.currentTimeMillis());
        saveSpam(c, b);
        return why;
    }

    /** 앱 화면에서 주인이 표시: spam이면 스팸으로 기억, 아니면 '스팸 아님'(다시 의심하지 않음) */
    static synchronized void markSpam(Context c, String number, boolean spam) {
        if (SpamBook.norm(number).isEmpty()) return;
        SpamBook b = spamBook(c);
        if (spam) b.remember(number, "", true, System.currentTimeMillis());
        else b.markOk(number);
        saveSpam(c, b);
    }

    static synchronized void forgetSpam(Context c, String number) {
        SpamBook b = spamBook(c);
        b.forget(number);
        saveSpam(c, b);
    }

    /** 앱 화면에 보여 줄 기억한 번호들: [{number, why, count, last, user, kind}] */
    static JSONArray spamList(Context c) {
        JSONArray out = new JSONArray();
        for (SpamBook.Entry e : spamBook(c).list()) {
            JSONObject o = new JSONObject();
            put(o, "number", e.number);
            put(o, "why", e.why);
            put(o, "count", e.count);
            put(o, "last", e.last);
            put(o, "user", e.user);
            put(o, "kind", SpamBook.kindLabel(SpamBook.kind(e.number)));
            out.put(o);
        }
        return out;
    }

    // ---------- 파일 ----------
    static File dir(Context c) {
        File d = new File(c.getFilesDir(), "aicall");
        if (!d.isDirectory() && !d.mkdirs()) return c.getFilesDir();
        return d;
    }

    static File clipDir(Context c) {
        File d = new File(dir(c), "voice");
        if (!d.isDirectory() && !d.mkdirs()) return dir(c);
        return d;
    }

    static File clip(Context c, String line) {
        return new File(clipDir(c), line + ".m4a");
    }

    static boolean validName(String s) {
        return s != null && s.matches("[A-Za-z0-9_.-]{1,80}") && !s.contains("..");
    }

    static boolean validLine(String s) {
        for (String[] l : CallBrain.LINES) if (l[0].equals(s)) return true;
        return false;
    }

    /** 녹음할 수 있는 문장들: [{id, label, text, has, ms}] */
    static JSONArray lines(Context c) {
        JSONObject s = settings(c);
        JSONArray out = new JSONArray();
        for (String[] l : CallBrain.LINES) {
            JSONObject o = new JSONObject();
            File f = clip(c, l[0]);
            put(o, "id", l[0]);
            put(o, "label", l[1]);
            put(o, "text", CallBrain.script(l[0], s.optString("owner"), s.optString("status")));
            put(o, "has", f.isFile() && f.length() > 1000);
            out.put(o);
        }
        return out;
    }

    // ---------- 음성 인식 연결 시험 결과 ----------
    static JSONObject sttTest(Context c) {
        try {
            return new JSONObject(prefs(c).getString("sttTest", "{}"));
        } catch (Exception e) {
            return new JSONObject();
        }
    }

    // ---------- WAV ----------
    /** 16비트 PCM(작은 끝 바이트 순서)을 WAV 파일로 저장한다 */
    static void writeWav(File f, byte[] pcm, int rate) throws IOException {
        try (OutputStream out = new FileOutputStream(f)) {
            int len = pcm.length;
            byte[] h = new byte[44];
            ascii(h, 0, "RIFF");
            le32(h, 4, 36 + len);
            ascii(h, 8, "WAVE");
            ascii(h, 12, "fmt ");
            le32(h, 16, 16);
            le16(h, 20, 1);          // PCM
            le16(h, 22, 1);          // 모노
            le32(h, 24, rate);
            le32(h, 28, rate * 2);   // 1초 바이트 수
            le16(h, 32, 2);
            le16(h, 34, 16);
            ascii(h, 36, "data");
            le32(h, 40, len);
            out.write(h);
            out.write(pcm);
        }
    }

    /** WAV(16비트 PCM)를 읽어 16kHz 모노 16비트 샘플로 바꾼다. 읽을 수 없는 형식이면 null */
    static short[] readWavAs16k(File f) throws IOException {
        byte[] all;
        try (InputStream in = new FileInputStream(f)) {
            ByteArrayOutputStream b = new ByteArrayOutputStream();
            byte[] buf = new byte[8192];
            int n;
            while ((n = in.read(buf)) > 0) {
                b.write(buf, 0, n);
                if (b.size() > 20 * 1024 * 1024) break;
            }
            all = b.toByteArray();
        }
        if (all.length < 44 || !"RIFF".equals(new String(all, 0, 4, "US-ASCII")) || !"WAVE".equals(new String(all, 8, 4, "US-ASCII"))) return null;
        int pos = 12, channels = 0, rate = 0, bits = 0, format = 0, dataAt = -1, dataLen = 0;
        while (pos + 8 <= all.length) {
            String id = new String(all, pos, 4, "US-ASCII");
            int size = rd32(all, pos + 4);
            int body = pos + 8;
            if (size < 0 || body + size > all.length) size = all.length - body;   // 길이를 모르는 data 덩어리(스트리밍 WAV)
            if ("data".equals(id) && size == 0) size = all.length - body;           // 길이를 나중에 채우지 않은 WAV
            if ("fmt ".equals(id) && size >= 16) {
                format = rd16(all, body);
                channels = rd16(all, body + 2);
                rate = rd32(all, body + 4);
                bits = rd16(all, body + 14);
            } else if ("data".equals(id)) {
                dataAt = body;
                dataLen = size;
                break;
            }
            pos = body + size + (size & 1);
        }
        if (dataAt < 0 || (format != 1 && format != 0xFFFE) || bits != 16 || channels < 1 || rate < 4000) return null;   // 0xFFFE: 확장 PCM
        int frames = dataLen / (2 * channels);
        double[] mono = new double[frames];
        for (int i = 0; i < frames; i++) {
            int sum = 0;
            for (int ch = 0; ch < channels; ch++) sum += (short) rd16(all, dataAt + (i * channels + ch) * 2);
            mono[i] = (double) sum / channels;
        }
        int outN = (int) ((long) frames * 16000 / rate);
        short[] out = new short[outN];
        for (int i = 0; i < outN; i++) {   // 선형 보간으로 16kHz에 맞춘다
            double src = (double) i * rate / 16000;
            int a = (int) src;
            double t = src - a;
            double v = a + 1 < frames ? mono[a] * (1 - t) + mono[a + 1] * t : mono[Math.min(a, frames - 1)];
            out[i] = (short) Math.max(-32768, Math.min(32767, Math.round(v)));
        }
        return out;
    }

    static byte[] toBytes(short[] s) {
        byte[] b = new byte[s.length * 2];
        for (int i = 0; i < s.length; i++) {
            b[2 * i] = (byte) (s[i] & 0xff);
            b[2 * i + 1] = (byte) ((s[i] >> 8) & 0xff);
        }
        return b;
    }

    /** 두 문장이 얼마나 같은지(두 글자 묶음이 겹치는 비율, 0~1) */
    static double similar(String a, String b) {
        Set<String> x = grams(a), y = grams(b);
        if (x.isEmpty() || y.isEmpty()) return 0;
        int same = 0;
        for (String g : x) if (y.contains(g)) same++;
        return (double) same / Math.max(x.size(), y.size());
    }

    private static Set<String> grams(String s) {
        String t = s == null ? "" : s.replaceAll("[^가-힣a-zA-Z0-9]", "");
        Set<String> out = new HashSet<>();
        for (int i = 0; i + 1 < t.length(); i++) out.add(t.substring(i, i + 2));
        return out;
    }

    // ---------- 작은 도구 ----------
    static void put(JSONObject o, String k, Object v) {
        try {
            o.put(k, v);
        } catch (Exception e) { /* 키가 비어 있을 때만 생김 */ }
    }

    private static int clamp(int v, int a, int b) {
        return Math.max(a, Math.min(b, v));
    }

    private static double clampD(double v, double a, double b) {
        return Double.isNaN(v) ? 1.0 : Math.max(a, Math.min(b, v));
    }

    private static String cut(String s, int n) {
        String t = s == null ? "" : s.trim();
        return t.length() > n ? t.substring(0, n) : t;
    }

    private static void ascii(byte[] b, int at, String s) {
        for (int i = 0; i < 4; i++) b[at + i] = (byte) s.charAt(i);
    }

    private static void le16(byte[] b, int at, int v) {
        b[at] = (byte) v;
        b[at + 1] = (byte) (v >> 8);
    }

    private static void le32(byte[] b, int at, int v) {
        b[at] = (byte) v;
        b[at + 1] = (byte) (v >> 8);
        b[at + 2] = (byte) (v >> 16);
        b[at + 3] = (byte) (v >> 24);
    }

    private static int rd16(byte[] b, int at) {
        return (b[at] & 0xff) | ((b[at + 1] & 0xff) << 8);
    }

    private static int rd32(byte[] b, int at) {
        return (b[at] & 0xff) | ((b[at + 1] & 0xff) << 8) | ((b[at + 2] & 0xff) << 16) | ((b[at + 3] & 0xff) << 24);
    }
}
EOF_AICALL
cat > "$A/app/src/main/java/com/pinpoint/radar/CallAssistService.java" <<'EOF_SERVICE'
package com.pinpoint.radar;

import android.Manifest;
import android.accessibilityservice.AccessibilityService;
import android.annotation.SuppressLint;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.database.Cursor;
import android.graphics.drawable.Icon;
import android.media.AudioAttributes;
import android.media.AudioDeviceInfo;
import android.media.AudioFormat;
import android.media.AudioManager;
import android.media.AudioRecord;
import android.media.MediaPlayer;
import android.media.MediaRecorder;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.ParcelFileDescriptor;
import android.os.PowerManager;
import android.os.SystemClock;
import android.provider.ContactsContract;
import android.speech.RecognitionListener;
import android.speech.RecognizerIntent;
import android.speech.SpeechRecognizer;
import android.speech.tts.TextToSpeech;
import android.speech.tts.UtteranceProgressListener;
import android.speech.tts.Voice;
import android.telecom.TelecomManager;
import android.telephony.TelephonyManager;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityWindowInfo;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Calendar;
import java.util.HashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;

/**
 * AI 전화 비서(접근성 서비스).
 * 전화가 와서 정한 시간(기본 10초) 안에 사람이 받지 않으면 대신 받고, 스피커폰으로 AI가 말하고 듣는다.
 *   벨 감지(전화 상태 방송) → 받기(TelecomManager, 안 되면 받기 버튼 누르기) → 스피커 켜기(소리 설정, 안 되면 스피커 버튼 누르기)
 *   → 첫마디(AI 비서라고 밝힘) → 상대 말 듣기(통화 중 마이크는 접근성 서비스만 쓸 수 있다)
 *   → 글자로 바꾸기(안드로이드 13+: 들은 소리를 음성 인식기에 직접 넘긴다. 안 되면 녹음만 받는다)
 *   → 대답(CallBrain 규칙) → … → 인사하고 끊기 → 요약 알림 · 기록 · 점검 결과
 * 일반 앱은 통화 음성에 직접 손댈 수 없어서, AI 목소리는 스피커로 나와 마이크로 상대에게 들어가고
 * 상대 목소리는 스피커로 나와 마이크로 다시 듣는다. 그래서 기종에 따라 안 될 수 있고, 통화마다 어디까지 됐는지 남긴다.
 */
public class CallAssistService extends AccessibilityService {
    static volatile CallAssistService instance;
    static final String ACTION_STOP = "com.pinpoint.radar.AICALL_STOP";
    private static final String CH = "aicall", CH_URGENT = "aicall_urgent";
    private static final int NOTI_LIVE = 7001, NOTI_DONE = 7002, NOTI_URGENT = 7003;
    private static final String[] ANSWER_WORDS = {"받기", "전화 받기", "통화 받기", "수락", "Answer", "Accept"};
    private static final String[] SPEAKER_WORDS = {"스피커", "스피커폰", "Speaker", "Speakerphone"};
    private static final String[] END_WORDS = {"통화 종료", "전화 끊기", "통화 끊기", "종료", "End call", "Hang up"};
    private static final String[] REJECT_WORDS = {"거절", "통화 거절", "Decline", "Reject"};
    private static final int RATE = 16000;
    private static final int MAX_PCM = RATE * 2 * 120;   // 한 통화에 남길 상대 목소리(최대 2분)
    private static final byte[] END = new byte[0];

    Handler main;
    private TextToSpeech tts;
    private boolean ttsReady;
    private int uttNo;
    private final Map<String, Runnable> ttsDone = new HashMap<>();
    private BroadcastReceiver phoneReceiver;
    private String lastState = TelephonyManager.EXTRA_STATE_IDLE;
    private String ringNumber;
    private long ringAt;                       // 벨이 울리기 시작한 때(원링 알아보기)
    private boolean spamChecked, spamHandled;   // 이번 벨에서 스팸 번호를 확인했나 · 스팸이라 받지 않기로 했나
    private Runnable answerTask, answerCheck;
    private boolean answering;
    private String answeredBy = "";
    private Session session;
    private SelfTest selfTest;
    private MediaPlayer player;
    private int savedCallVol = -1, savedMusicVol = -1;
    private PowerManager.WakeLock wake;

    // ---------- 서비스 생명 주기 ----------
    @Override
    protected void onServiceConnected() {
        super.onServiceConnected();
        main = new Handler(Looper.getMainLooper());   // instance보다 먼저(앱 화면이 instance를 보자마자 main을 쓴다)
        instance = this;
        makeChannels();
        tts = new TextToSpeech(this, status -> {
            ttsReady = status == TextToSpeech.SUCCESS;
            if (!ttsReady) return;
            tts.setLanguage(Locale.KOREAN);
            tts.setOnUtteranceProgressListener(new UtteranceProgressListener() {
                @Override
                public void onStart(String id) { }

                @Override
                public void onDone(String id) { ttsFinished(id); }

                @Override
                @SuppressWarnings("deprecation")
                public void onError(String id) { ttsFinished(id); }

                @Override
                public void onError(String id, int code) { ttsFinished(id); }

                @Override
                public void onStop(String id, boolean interrupted) { ttsFinished(id); }
            });
        });
        phoneReceiver = new BroadcastReceiver() {
            @Override
            @SuppressWarnings("deprecation")
            public void onReceive(Context c, Intent i) {
                onPhoneState(i.getStringExtra(TelephonyManager.EXTRA_STATE), i.getStringExtra(TelephonyManager.EXTRA_INCOMING_NUMBER));
            }
        };
        IntentFilter f = new IntentFilter(TelephonyManager.ACTION_PHONE_STATE_CHANGED);
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(phoneReceiver, f, Context.RECEIVER_EXPORTED);
        else registerReceiver(phoneReceiver, f);
        setLive(null, "대기 중");
    }

    @Override
    public void onAccessibilityEvent(AccessibilityEvent event) {
        // 화면 변화는 쓰지 않는다(받기·스피커 버튼은 필요할 때 직접 찾는다)
    }

    @Override
    public void onInterrupt() { }

    @Override
    public boolean onUnbind(Intent intent) {
        shutdown();
        return super.onUnbind(intent);
    }

    @Override
    public void onDestroy() {
        shutdown();
        super.onDestroy();
    }

    private void shutdown() {
        if (instance == null) return;
        instance = null;
        try { unregisterReceiver(phoneReceiver); } catch (Exception e) { /* 이미 해제됨 */ }
        cancelAnswer();
        if (session != null) session.finish("서비스 꺼짐");
        if (selfTest != null) selfTest.cancel();
        if (tts != null) tts.shutdown();
        setLive(null, "꺼짐");
    }

    // ---------- 앱 화면에서 부르는 기능 ----------
    /** 대화 연습: 전화 없이 폰 스피커·마이크로 AI와 대화해 본다 */
    static boolean startPractice() {
        CallAssistService s = instance;
        if (s == null) return false;
        s.main.post(() -> {
            if (s.session != null || s.selfTest != null) return;
            s.session = s.new Session(true, null, null);
            s.main.postDelayed(() -> { if (s.session != null) s.session.begin(); }, 300);
        });
        return true;
    }

    /** 음성 인식 연결 시험: 기계 목소리로 만든 문장을 마이크 대신 음성 인식기에 넣어 알아듣는지 본다 */
    static boolean startSelfTest() {
        CallAssistService s = instance;
        if (s == null) return false;
        s.main.post(() -> {
            if (s.session != null || s.selfTest != null) return;
            s.selfTest = s.new SelfTest();
            s.selfTest.start();
        });
        return true;
    }

    /** AI를 멈춘다(통화는 끊지 않는다: 사람이 이어받는다) */
    static void stopAll() {
        CallAssistService s = instance;
        if (s != null) s.main.post(s::stopByUser);
    }

    void stopByUser() {
        if (session != null) session.finish("직접 통화");
        if (selfTest != null) selfTest.cancel();
    }

    /** 알림의 'AI 멈추고 내가 통화' 버튼 */
    public static class StopReceiver extends BroadcastReceiver {
        @Override
        public void onReceive(Context c, Intent i) {
            if (ACTION_STOP.equals(i.getAction())) stopAll();
        }
    }

    // ---------- 전화 상태 ----------
    private void onPhoneState(String state, String number) {
        if (state == null) return;
        if (TelephonyManager.EXTRA_STATE_RINGING.equals(state)) {
            if (number != null && !number.isEmpty()) ringNumber = number;   // 번호는 두 번째 방송에만 올 때가 있다
            if (TelephonyManager.EXTRA_STATE_RINGING.equals(lastState)) {
                checkRingSpam();
                return;
            }
            boolean busy = TelephonyManager.EXTRA_STATE_OFFHOOK.equals(lastState);   // 통화 중에 온 두 번째 전화는 건드리지 않는다
            lastState = state;
            if (busy) return;
            ringAt = SystemClock.elapsedRealtime();
            spamChecked = spamHandled = false;
            if (session != null && session.practice) session.finish("전화가 와서 연습을 멈춤");
            if (selfTest != null) selfTest.cancel();
            onRingStart();
            checkRingSpam();
            return;
        }
        String prev = lastState;
        lastState = state;
        if (TelephonyManager.EXTRA_STATE_OFFHOOK.equals(state)) {
            cancelAnswer();
            if (TelephonyManager.EXTRA_STATE_RINGING.equals(prev) && answering) {
                answering = false;
                startCallSession();
            }
            return;
        }
        if (TelephonyManager.EXTRA_STATE_IDLE.equals(state)) {
            cancelAnswer();
            if (TelephonyManager.EXTRA_STATE_RINGING.equals(prev) && !answering && !spamHandled) noteShortRing();
            answering = false;
            if (session != null && !session.practice) session.finish("통화가 끊김");
            ringNumber = null;
        }
    }

    private void onRingStart() {
        JSONObject set = AiCall.settings(this);
        if (!set.optBoolean("on", false) || session != null) return;
        int wait = set.optInt("wait", 10);
        setLive(null, "전화가 와요 · " + wait + "초 안에 안 받으면 AI가 받아요");
        answerTask = this::tryAnswer;
        main.postDelayed(answerTask, wait * 1000L);
    }

    /**
     * 스팸으로 기억한 번호가 울리면 설정대로: ai(기본) AI가 받아 짧게 거절 · reject 받지 않고 바로 끊기 · ignore AI가 받지 않고 울리게 두기.
     * 연락처에 있는 번호는 건드리지 않는다
     */
    private void checkRingSpam() {
        if (spamChecked || ringNumber == null || ringNumber.trim().isEmpty() || session != null) return;
        spamChecked = true;
        JSONObject set = AiCall.settings(this);
        String act = set.optString("spamAct", "ai");
        if (!set.optBoolean("on", false) || "ai".equals(act) || lookupName(ringNumber) != null) return;
        SpamBook.Entry e = AiCall.spamBook(this).get(ringNumber);
        if (e == null) return;
        spamHandled = true;
        cancelAnswer();
        boolean rejected = "reject".equals(act) && rejectRinging();
        AiCall.rememberSpam(this, ringNumber, e.why);   // 몇 번째인지 센다
        JSONObject rec = new JSONObject();
        AiCall.put(rec, "t", System.currentTimeMillis());
        AiCall.put(rec, "number", ringNumber);
        AiCall.put(rec, "name", "");
        AiCall.put(rec, "summary", (rejected ? "스팸으로 기억한 번호라 받지 않고 끊었어요" : "스팸으로 기억한 번호라 AI가 받지 않았어요") + " (" + e.why + ", " + (e.count + 1) + "번째)");
        AiCall.put(rec, "spam", true);
        AiCall.put(rec, "spamWhy", e.why);
        AiCall.put(rec, "skipped", true);
        AiCall.put(rec, "kind", SpamBook.kindLabel(SpamBook.kind(ringNumber)));
        AiCall.addLog(this, rec);
        setLive(null, rejected ? "스팸으로 기억한 번호라 끊었어요" : "스팸으로 기억한 번호예요 · AI가 받지 않아요");
    }

    /** 울리는 전화를 거절한다(전화 받기 권한이 있으면 바로, 없으면 화면의 '거절' 버튼) */
    @SuppressLint("MissingPermission")
    @SuppressWarnings("deprecation")
    private boolean rejectRinging() {
        try {
            TelecomManager tm = (TelecomManager) getSystemService(Context.TELECOM_SERVICE);
            if (Build.VERSION.SDK_INT >= 28 && tm != null && checkSelfPermission(Manifest.permission.ANSWER_PHONE_CALLS) == PackageManager.PERMISSION_GRANTED && tm.endCall()) return true;
        } catch (Exception e) { /* 아래 버튼 누르기로 */ }
        return clickWord(REJECT_WORDS, false);
    }

    /** 모르는 번호가 4초 안에 끊겼다: 원링(되걸기 유도) 낌새로 적고 기록에 남긴다 */
    private void noteShortRing() {
        String n = ringNumber;
        long d = SystemClock.elapsedRealtime() - ringAt;
        if (n == null || n.trim().isEmpty() || ringAt == 0 || d > 4000) return;
        if (!AiCall.settings(this).optBoolean("on", false) || lookupName(n) != null) return;
        String why = AiCall.spamHint(this, n, "onering");
        JSONObject rec = new JSONObject();
        AiCall.put(rec, "t", System.currentTimeMillis());
        AiCall.put(rec, "number", n);
        AiCall.put(rec, "name", "");
        AiCall.put(rec, "summary", "짧게 울리고 끊긴 전화예요. 모르는 번호면 다시 걸지 않는 게 좋아요." + (why != null ? " (두 번째라 스팸으로 기억했어요)" : ""));
        AiCall.put(rec, "oneRing", true);
        AiCall.put(rec, "spam", why != null);
        if (why != null) AiCall.put(rec, "spamWhy", why);
        AiCall.put(rec, "skipped", true);
        AiCall.put(rec, "kind", SpamBook.kindLabel(SpamBook.kind(n)));
        AiCall.addLog(this, rec);
        setLive(null, "짧게 울리고 끊긴 전화가 있었어요");
    }

    private void cancelAnswer() {
        if (answerTask != null) main.removeCallbacks(answerTask);
        if (answerCheck != null) main.removeCallbacks(answerCheck);
        answerTask = answerCheck = null;
    }

    private void tryAnswer() {
        answerTask = null;
        if (!TelephonyManager.EXTRA_STATE_RINGING.equals(lastState) || session != null || spamHandled) return;   // 그사이 받았거나 끊겼다(또는 스팸이라 두기로 했다)
        if (selfTest != null) selfTest.cancel();
        JSONObject set = AiCall.settings(this);
        String name = lookupName(ringNumber);
        String who = set.optString("who", "all");
        if (("contacts".equals(who) && name == null) || ("unknown".equals(who) && name != null)) {
            setLive(null, "이 전화는 AI가 받지 않아요(받을 전화 설정)");
            return;
        }
        answering = true;
        answeredBy = answerCall();
        if (answeredBy.isEmpty()) {
            answering = false;
            failedRecord(name, "받기 실패: '전화 받기' 권한이 없고 받기 버튼도 찾지 못했어요");
            return;
        }
        answerCheck = () -> {   // 2.5초 안에 통화가 이어지지 않으면 받기 버튼을 한 번 더 눌러 본다
            answerCheck = null;
            if (!answering || !TelephonyManager.EXTRA_STATE_RINGING.equals(lastState)) return;
            if (clickWord(ANSWER_WORDS, false)) {
                answeredBy = "click";
                answerCheck = () -> {
                    answerCheck = null;
                    if (answering && TelephonyManager.EXTRA_STATE_RINGING.equals(lastState)) {
                        answering = false;
                        failedRecord(lookupName(ringNumber), "받기 실패: 받기를 눌렀는데 통화가 이어지지 않았어요");
                    }
                };
                main.postDelayed(answerCheck, 3000);
            } else {
                answering = false;
                failedRecord(name, "받기 실패: 통화가 이어지지 않았어요");
            }
        };
        main.postDelayed(answerCheck, 2500);
    }

    private void failedRecord(String name, String why) {
        JSONObject rec = new JSONObject();
        AiCall.put(rec, "t", System.currentTimeMillis());
        AiCall.put(rec, "number", ringNumber == null ? "" : ringNumber);
        AiCall.put(rec, "name", name == null ? "" : name);
        AiCall.put(rec, "summary", why);
        AiCall.put(rec, "failed", true);
        AiCall.addLog(this, rec);
        setLive(null, why);
    }

    private void startCallSession() {
        session = new Session(false, ringNumber, lookupName(ringNumber));
        wakeOn(session.set.optInt("maxSec", 150) + 60);   // 화면이 꺼지면 통화 중 마이크가 막힐 수 있어 통화하는 동안 화면을 켜 둔다
        volumesUp();
        speakerOn();
        main.postDelayed(() -> ensureSpeaker(1), 700);
        main.postDelayed(() -> { if (session != null && !session.started) session.begin(); }, 1500);   // 통화 소리 길이 열리기를 기다린다
    }

    // ---------- 받기 · 끊기 · 스피커 · 음량 ----------
    @SuppressLint("MissingPermission")
    @SuppressWarnings("deprecation")
    private String answerCall() {
        try {
            TelecomManager tm = (TelecomManager) getSystemService(Context.TELECOM_SERVICE);
            if (tm != null && checkSelfPermission(Manifest.permission.ANSWER_PHONE_CALLS) == PackageManager.PERMISSION_GRANTED) {
                tm.acceptRingingCall();
                return "telecom";
            }
        } catch (Exception e) { /* 아래 버튼 누르기로 */ }
        return clickWord(ANSWER_WORDS, false) ? "click" : "";
    }

    @SuppressLint("MissingPermission")
    @SuppressWarnings("deprecation")
    private void endCall() {
        boolean ok = false;
        try {
            TelecomManager tm = (TelecomManager) getSystemService(Context.TELECOM_SERVICE);
            if (Build.VERSION.SDK_INT >= 28 && tm != null && checkSelfPermission(Manifest.permission.ANSWER_PHONE_CALLS) == PackageManager.PERMISSION_GRANTED) ok = tm.endCall();
        } catch (Exception e) { /* 아래 버튼 누르기로 */ }
        if (ok || clickWord(END_WORDS, false)) return;
        // 통화 화면이 뒤에 있으면 버튼을 못 찾는다: 앞으로 가져와 한 번 더
        showInCall();
        main.postDelayed(() -> {
            if (TelephonyManager.EXTRA_STATE_OFFHOOK.equals(lastState)) clickWord(END_WORDS, false);
        }, 700);
    }

    /** 통화 화면을 앞으로(스피커·종료 버튼을 누르려면 화면에 있어야 한다) */
    @SuppressLint("MissingPermission")
    private void showInCall() {
        try {
            TelecomManager tm = (TelecomManager) getSystemService(Context.TELECOM_SERVICE);
            if (tm != null && checkSelfPermission(Manifest.permission.READ_PHONE_STATE) == PackageManager.PERMISSION_GRANTED) tm.showInCallScreen(false);
        } catch (Exception e) { /* 무시 */ }
    }

    /** 지금 통화 소리가 어디로 나가나(점검 결과용): speaker · earpiece · bluetooth · headset · ? */
    @SuppressWarnings("deprecation")
    private String route() {
        try {
            AudioManager am = (AudioManager) getSystemService(AUDIO_SERVICE);
            if (am == null) return "?";
            if (Build.VERSION.SDK_INT >= 31) {
                AudioDeviceInfo d = am.getCommunicationDevice();
                if (d == null) return "?";
                switch (d.getType()) {
                    case AudioDeviceInfo.TYPE_BUILTIN_SPEAKER: return "speaker";
                    case AudioDeviceInfo.TYPE_BUILTIN_EARPIECE: return "earpiece";
                    case AudioDeviceInfo.TYPE_BLUETOOTH_SCO: case AudioDeviceInfo.TYPE_BLE_HEADSET: return "bluetooth";
                    case AudioDeviceInfo.TYPE_WIRED_HEADSET: case AudioDeviceInfo.TYPE_WIRED_HEADPHONES: case AudioDeviceInfo.TYPE_USB_HEADSET: return "headset";
                    default: return "?";
                }
            }
            if (am.isBluetoothScoOn()) return "bluetooth";
            return am.isSpeakerphoneOn() ? "speaker" : "earpiece";
        } catch (Exception e) {
            return "?";
        }
    }

    @SuppressWarnings("deprecation")
    private void speakerOn() {
        AudioManager am = (AudioManager) getSystemService(AUDIO_SERVICE);
        if (am == null) return;
        try { am.setSpeakerphoneOn(true); } catch (Exception e) { /* 기종에 따라 막힘 */ }
        if (Build.VERSION.SDK_INT >= 31) {
            try {
                for (AudioDeviceInfo d : am.getAvailableCommunicationDevices()) {
                    if (d.getType() == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER) {
                        am.setCommunicationDevice(d);
                        break;
                    }
                }
            } catch (Exception e) { /* 기종에 따라 막힘 */ }
        }
    }

    @SuppressWarnings("deprecation")
    private boolean speakerIsOn() {
        AudioManager am = (AudioManager) getSystemService(AUDIO_SERVICE);
        if (am == null) return false;
        if (Build.VERSION.SDK_INT >= 31) {
            AudioDeviceInfo d = am.getCommunicationDevice();
            if (d != null) return d.getType() == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER;
        }
        return am.isSpeakerphoneOn();
    }

    /** 스피커가 켜졌는지 확인하고, 안 켜졌으면 통화 화면의 '스피커' 버튼을 누른다(최대 3번) */
    private void ensureSpeaker(int tries) {
        Session s = session;
        if (s == null || s.practice || s.stopped) return;
        if (speakerIsOn()) {
            AiCall.put(s.diag, "speaker", s.speakerHow.isEmpty() ? "api" : s.speakerHow);
            AiCall.put(s.diag, "route", route());
            return;
        }
        if (!s.inCallShown) {   // 스피커 버튼은 통화 화면에 있다: 다른 앱을 보던 중이면 통화 화면을 앞으로 가져온 뒤 누른다
            s.inCallShown = true;
            showInCall();
            speakerOn();
            main.postDelayed(() -> ensureSpeaker(tries), 700);
            return;
        }
        // 화면의 스피커 버튼은 한 번만 누른다(켜졌는지 폰이 제대로 알려 주지 않으면 두 번째에 다시 꺼질 수 있다)
        if (s.speakerHow.isEmpty() && clickWord(SPEAKER_WORDS, true)) s.speakerHow = "click";
        else speakerOn();
        if (tries < 3) main.postDelayed(() -> ensureSpeaker(tries + 1), 800);
        else {
            AiCall.put(s.diag, "speaker", speakerIsOn() ? (s.speakerHow.isEmpty() ? "api" : s.speakerHow) : (s.speakerHow.isEmpty() ? "off" : "click?"));
            AiCall.put(s.diag, "route", route());
        }
    }

    /** 끝나면 이 앱이 고른 통화 소리 장치를 돌려놓는다(다음 통화에 남지 않게) */
    private void speakerReset() {
        if (Build.VERSION.SDK_INT < 31) return;
        try {
            AudioManager am = (AudioManager) getSystemService(AUDIO_SERVICE);
            if (am != null) am.clearCommunicationDevice();
        } catch (Exception e) { /* 무시 */ }
    }

    @SuppressWarnings("deprecation")
    private void wakeOn(int sec) {
        try {
            PowerManager pm = (PowerManager) getSystemService(POWER_SERVICE);
            if (pm == null) return;
            if (wake == null) {
                wake = pm.newWakeLock(PowerManager.SCREEN_DIM_WAKE_LOCK | PowerManager.ACQUIRE_CAUSES_WAKEUP, "pinpoint:aicall");
                wake.setReferenceCounted(false);
            }
            wake.acquire(sec * 1000L);
        } catch (Exception e) { /* 화면 유지 없이 계속 */ }
    }

    private void wakeOff() {
        try { if (wake != null && wake.isHeld()) wake.release(); } catch (Exception e) { /* 무시 */ }
    }

    private void volumesUp() {
        AudioManager am = (AudioManager) getSystemService(AUDIO_SERVICE);
        if (am == null) return;
        try {
            savedCallVol = am.getStreamVolume(AudioManager.STREAM_VOICE_CALL);
            am.setStreamVolume(AudioManager.STREAM_VOICE_CALL, am.getStreamMaxVolume(AudioManager.STREAM_VOICE_CALL), 0);
        } catch (Exception e) { savedCallVol = -1; }
        try {
            savedMusicVol = am.getStreamVolume(AudioManager.STREAM_MUSIC);
            am.setStreamVolume(AudioManager.STREAM_MUSIC, am.getStreamMaxVolume(AudioManager.STREAM_MUSIC), 0);
        } catch (Exception e) { savedMusicVol = -1; }
    }

    private void volumesBack() {
        AudioManager am = (AudioManager) getSystemService(AUDIO_SERVICE);
        if (am == null) return;
        try { if (savedCallVol >= 0) am.setStreamVolume(AudioManager.STREAM_VOICE_CALL, savedCallVol, 0); } catch (Exception e) { /* 무시 */ }
        try { if (savedMusicVol >= 0) am.setStreamVolume(AudioManager.STREAM_MUSIC, savedMusicVol, 0); } catch (Exception e) { /* 무시 */ }
        savedCallVol = savedMusicVol = -1;
    }

    /** 화면(통화 화면·알림)에서 글자가 정확히 같은 버튼을 찾아 누른다. toggleOn이면 이미 켜져 있을 때 누르지 않는다 */
    private boolean clickWord(String[] words, boolean toggleOn) {
        List<AccessibilityNodeInfo> roots = new ArrayList<>();
        try {
            for (AccessibilityWindowInfo w : getWindows()) {
                AccessibilityNodeInfo r = w.getRoot();
                if (r != null) roots.add(r);
            }
        } catch (Exception e) { /* 창 목록을 못 읽으면 지금 창만 */ }
        try {
            AccessibilityNodeInfo active = getRootInActiveWindow();
            if (active != null) roots.add(active);
        } catch (Exception e) { /* 무시 */ }
        for (AccessibilityNodeInfo root : roots) {
            for (String word : words) {
                List<AccessibilityNodeInfo> found;
                try { found = root.findAccessibilityNodeInfosByText(word); } catch (Exception e) { continue; }
                if (found == null) continue;
                for (AccessibilityNodeInfo n : found) {
                    if (n == null || !sameLabel(n, word)) continue;
                    AccessibilityNodeInfo c = n;
                    int up = 0;
                    while (c != null && !c.isClickable() && up++ < 4) c = c.getParent();
                    if (toggleOn && (isOn(n) || (c != null && isOn(c)))) return true;   // 이미 켜져 있다
                    if (c != null && c.isEnabled() && c.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return true;
                }
            }
        }
        return false;
    }

    // 버튼 이름 뒤에 상태가 붙는 기종이 있다: "스피커, 꺼짐" · "스피커 켜짐" · "받기 버튼" · "Speaker, off"
    private static final java.util.regex.Pattern STATE_TAIL = java.util.regex.Pattern.compile(
        "^[,(]|^(켜짐|꺼짐|켜기|끄기|켬|끔|사용 중|사용 안 함|버튼|on|off|button)", java.util.regex.Pattern.CASE_INSENSITIVE);

    static boolean labelMatches(CharSequence cs, String word) {
        if (cs == null) return false;
        String t = cs.toString().trim();
        if (t.equalsIgnoreCase(word)) return true;
        if (t.length() > word.length() + 10 || !t.toLowerCase(Locale.ROOT).startsWith(word.toLowerCase(Locale.ROOT))) return false;
        String rest = t.substring(word.length()).trim();
        return rest.isEmpty() || STATE_TAIL.matcher(rest).find();
    }

    private static boolean sameLabel(AccessibilityNodeInfo n, String word) {
        return labelMatches(n.getText(), word) || labelMatches(n.getContentDescription(), word);
    }

    /** 스위치가 켜져 있나: 체크·선택 상태, 또는 이름에 붙은 "켜짐"·"on" */
    static boolean isOn(AccessibilityNodeInfo n) {
        if (n.isChecked() || n.isSelected()) return true;
        String t = (n.getText() == null ? "" : n.getText().toString()) + " " + (n.getContentDescription() == null ? "" : n.getContentDescription().toString());
        return t.contains("켜짐") || t.contains("사용 중") || t.toLowerCase(Locale.ROOT).matches(".*[ ,]on\\b.*");
    }

    private String lookupName(String number) {
        if (number == null || number.trim().isEmpty() || checkSelfPermission(Manifest.permission.READ_CONTACTS) != PackageManager.PERMISSION_GRANTED) return null;
        Uri u = Uri.withAppendedPath(ContactsContract.PhoneLookup.CONTENT_FILTER_URI, Uri.encode(number));
        try (Cursor c = getContentResolver().query(u, new String[]{ContactsContract.PhoneLookup.DISPLAY_NAME}, null, null, null)) {
            if (c != null && c.moveToFirst()) {
                String n = c.getString(0);
                return n == null || n.trim().isEmpty() ? null : n.trim();
            }
        } catch (Exception e) { /* 못 찾으면 모르는 번호 */ }
        return null;
    }

    // ---------- 말하기(기계 목소리 · 녹음해 둔 사람 목소리) ----------
    private void ttsFinished(String id) {
        if (main == null) return;
        main.post(() -> {
            Runnable r = ttsDone.remove(id);
            if (r != null) r.run();
        });
    }

    private AudioAttributes attrs(boolean media) {
        return new AudioAttributes.Builder()
            .setUsage(media ? AudioAttributes.USAGE_MEDIA : AudioAttributes.USAGE_VOICE_COMMUNICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build();
    }

    /**
     * 기계 목소리로 말하고 끝나면 next. 목소리 엔진이 소식이 없어도 글자 수로 정한 시간이 지나면 넘어간다.
     * 읽을 때는 CallBrain.speakable로 바꾼다(전화번호는 한 자리씩, AI는 "에이아이"). slow면 10% 남짓 천천히(못 들었다고 할 때 사람처럼)
     */
    private void speakTts(String text, JSONObject set, boolean media, boolean slow, Runnable next) {
        final String spoken = CallBrain.speakable(text);
        if (!ttsReady) {
            main.postDelayed(next, 400);
            return;
        }
        try {
            String vName = set.optString("voice", "");
            if (!vName.isEmpty() && tts.getVoices() != null) {
                for (Voice v : tts.getVoices()) {
                    if (vName.equals(v.getName())) {
                        tts.setVoice(v);
                        break;
                    }
                }
            } else {
                tts.setLanguage(Locale.KOREAN);
            }
            tts.setPitch((float) set.optDouble("pitch", 1.0));
            tts.setSpeechRate((float) (set.optDouble("rate", 1.0) * (slow ? 0.88 : 1.0)));
            tts.setAudioAttributes(attrs(media));
        } catch (Exception e) { /* 기본 목소리로 */ }
        final String id = "ai" + (++uttNo);
        final boolean[] once = {false};
        Runnable done = () -> {
            if (once[0]) return;
            once[0] = true;
            ttsDone.remove(id);
            main.postDelayed(next, 250);   // 말이 끝나고 잠깐 쉰 뒤 듣는다(내 목소리 끝자락이 들어가지 않게)
        };
        ttsDone.put(id, done);
        Bundle p = new Bundle();
        p.putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME, 1f);
        int r = tts.speak(spoken, TextToSpeech.QUEUE_FLUSH, p, id);
        if (r != TextToSpeech.SUCCESS) {
            done.run();
            return;
        }
        double rate = Math.max(0.4, set.optDouble("rate", 1.0) * (slow ? 0.88 : 1.0));
        main.postDelayed(done, 4000L + (long) (spoken.length() * 220 / rate));   // 안전장치(느리게 말할수록 길게)
    }

    /** 녹음해 둔 사람 목소리를 튼다. 못 틀면 기계 목소리로 */
    private void playClip(File f, String text, JSONObject set, boolean media, boolean slow, Runnable next) {
        stopPlayer();
        final boolean[] once = {false};
        Runnable done = () -> {
            if (once[0]) return;
            once[0] = true;
            stopPlayer();
            main.postDelayed(next, 250);
        };
        try {
            MediaPlayer mp = new MediaPlayer();
            player = mp;
            mp.setAudioAttributes(attrs(media));
            mp.setDataSource(f.getAbsolutePath());
            mp.setOnCompletionListener(m -> main.post(done));
            mp.setOnErrorListener((m, what, extra) -> {
                main.post(() -> {
                    if (once[0]) return;
                    once[0] = true;
                    stopPlayer();
                    speakTts(text, set, media, slow, next);
                });
                return true;
            });
            mp.prepare();
            mp.setVolume(1f, 1f);
            mp.start();
            main.postDelayed(done, Math.max(2000, mp.getDuration()) + 3000L);   // 안전장치
        } catch (Exception e) {
            once[0] = true;
            stopPlayer();
            speakTts(text, set, media, slow, next);
        }
    }

    private void stopPlayer() {
        MediaPlayer mp = player;
        player = null;
        if (mp == null) return;
        try { mp.stop(); } catch (Exception e) { /* 무시 */ }
        try { mp.release(); } catch (Exception e) { /* 무시 */ }
    }

    private void stopVoice() {
        stopPlayer();
        ttsDone.clear();
        try { if (tts != null) tts.stop(); } catch (Exception e) { /* 무시 */ }
    }

    // ---------- 통화 중 듣는 마이크 방식 ----------
    static int sourceFor(String s) {
        if ("mic".equals(s)) return MediaRecorder.AudioSource.MIC;
        if ("raw".equals(s)) return MediaRecorder.AudioSource.UNPROCESSED;
        return MediaRecorder.AudioSource.VOICE_RECOGNITION;
    }

    static String sourceLabel(int src) {
        if (src == MediaRecorder.AudioSource.MIC) return "mic";
        if (src == MediaRecorder.AudioSource.UNPROCESSED) return "raw";
        return "rec";
    }

    // ---------- 음성 인식(안드로이드 13+, 들은 소리를 직접 넘긴다) ----------
    static boolean sttPossible(Context c) {
        return Build.VERSION.SDK_INT >= 33 && SpeechRecognizer.isRecognitionAvailable(c);
    }

    private SpeechRecognizer makeRecognizer(String[] engineOut) {
        String pref = AiCall.prefs(this).getString("sttEngine", "device");
        if (Build.VERSION.SDK_INT >= 31 && !"default".equals(pref) && SpeechRecognizer.isOnDeviceRecognitionAvailable(this)) {
            engineOut[0] = "device";
            return SpeechRecognizer.createOnDeviceSpeechRecognizer(this);
        }
        if (SpeechRecognizer.isRecognitionAvailable(this)) {
            engineOut[0] = "default";
            return SpeechRecognizer.createSpeechRecognizer(this);
        }
        return null;
    }

    private Intent recognizeIntent(ParcelFileDescriptor source) {
        Intent it = new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH);
        it.putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM);
        it.putExtra(RecognizerIntent.EXTRA_LANGUAGE, "ko-KR");
        it.putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 3);
        it.putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, false);
        if (Build.VERSION.SDK_INT >= 33) {
            it.putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE, source);
            it.putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_CHANNEL_COUNT, 1);
            it.putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_ENCODING, AudioFormat.ENCODING_PCM_16BIT);
            it.putExtra(RecognizerIntent.EXTRA_AUDIO_SOURCE_SAMPLING_RATE, RATE);
        }
        return it;
    }

    /** 음성 인식기 하나를 쓰는 동안의 연결: 들은 소리는 관(pipe)으로 넘기고, 관을 닫으면 결과가 온다 */
    private final class Recog {
        final String[] engine = {""};
        final LinkedBlockingQueue<byte[]> q = new LinkedBlockingQueue<>();
        SpeechRecognizer rec;
        ParcelFileDescriptor readFd, writeFd;
        Thread writer;
        ArrayList<String> texts;
        String error = "";
        volatile boolean done;
        boolean broken;
        Runnable onDone;

        boolean start(Runnable whenDone) {   // 화면 스레드에서
            onDone = whenDone;
            if (Build.VERSION.SDK_INT < 33) { error = "old"; broken = true; return false; }
            try {
                ParcelFileDescriptor[] p = ParcelFileDescriptor.createPipe();
                readFd = p[0];
                writeFd = p[1];
                rec = makeRecognizer(engine);
                if (rec == null) { error = "none"; broken = true; close(); return false; }
                rec.setRecognitionListener(new RecognitionListener() {
                    @Override public void onReadyForSpeech(Bundle b) { }
                    @Override public void onBeginningOfSpeech() { }
                    @Override public void onRmsChanged(float v) { }
                    @Override public void onBufferReceived(byte[] b) { }
                    @Override public void onEndOfSpeech() { }
                    @Override public void onPartialResults(Bundle b) { }
                    @Override public void onEvent(int t, Bundle b) { }

                    @Override
                    public void onError(int code) {
                        error = "e" + code;
                        // 12·13: 이 인식기에 한국어가 없음, 5: 이 방식을 못 씀 → 다음에는 기본 인식기로
                        if ("device".equals(engine[0]) && (code == 12 || code == 13 || code == 5)) {
                            AiCall.prefs(CallAssistService.this).edit().putString("sttEngine", "default").apply();
                        }
                        if (code == 12 || code == 13 || code == 5 || code == 9) broken = true;
                        finish();
                    }

                    @Override
                    public void onResults(Bundle b) {
                        texts = b == null ? null : b.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION);
                        finish();
                    }
                });
                writer = new Thread(() -> {
                    try (OutputStream out = new ParcelFileDescriptor.AutoCloseOutputStream(writeFd)) {
                        while (true) {
                            byte[] b = q.poll(20, TimeUnit.SECONDS);
                            if (b == null || b == END) break;
                            out.write(b);
                        }
                    } catch (Exception e) { /* 인식기가 관을 닫음 */ }
                }, "aicall-stt");
                rec.startListening(recognizeIntent(readFd));
                writer.start();
                return true;
            } catch (Exception e) {
                error = "stt " + e.getClass().getSimpleName();
                broken = true;
                close();
                return false;
            }
        }

        void feed(byte[] chunk) { if (writer != null && !done) q.offer(chunk); }

        void endAudio() { q.offer(END); }   // 관을 닫으면 인식기가 결과를 낸다

        private void finish() {
            if (done) return;
            done = true;
            Runnable r = onDone;
            onDone = null;
            q.offer(END);
            main.post(this::close);   // 인식기 콜백 안에서 바로 없애지 않는다
            if (r != null) r.run();
        }

        void timeout() {
            if (done) return;
            if (error.isEmpty()) error = "timeout";
            finish();
        }

        void close() {
            q.offer(END);
            SpeechRecognizer r = rec;
            rec = null;
            if (r != null) {
                try { r.cancel(); } catch (Exception e) { /* 무시 */ }
                try { r.destroy(); } catch (Exception e) { /* 무시 */ }
            }
            try { if (readFd != null) readFd.close(); } catch (Exception e) { /* 무시 */ }
            readFd = null;
            if (writer == null) {
                try { if (writeFd != null) writeFd.close(); } catch (Exception e) { /* 무시 */ }
            }
            writeFd = null;
        }
    }

    // ---------- 한 차례 듣기: 마이크 → 말 시작·끝 찾기 → (음성 인식) ----------
    private final class Turn {
        final boolean useStt;
        final int noSpeechMs, maxMs;
        final ByteArrayOutputStream pcm = new ByteArrayOutputStream();
        volatile boolean running, cancelled;
        boolean voice, delivered, captureDone;
        int maxLevel;
        String error = "";
        AudioRecord rec;
        Thread thread;
        Recog recog;
        Runnable resultWait;
        final Runnable onDone;
        final int source;
        String sourceName = "";

        Turn(boolean useStt, int noSpeechMs, int maxMs, int source, Runnable onDone) {
            this.useStt = useStt;
            this.noSpeechMs = noSpeechMs;
            this.maxMs = maxMs;
            this.source = source;
            this.onDone = onDone;
        }

        @SuppressLint("MissingPermission")
        private AudioRecord open(int src) {
            int min = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT);
            try {
                AudioRecord r = new AudioRecord(src, RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, Math.max(min, RATE * 2));
                if (r.getState() == AudioRecord.STATE_INITIALIZED) return r;
                r.release();
            } catch (Exception e) { /* 이 방식은 이 폰에서 안 됨 */ }
            return null;
        }

        void start() {
            if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                error = "mic-permission";
                deliver();
                return;
            }
            rec = open(source);
            sourceName = sourceLabel(source);
            if (rec == null && source != MediaRecorder.AudioSource.VOICE_RECOGNITION) {   // 고른 방식이 안 되면 기본(음성 인식용)으로
                rec = open(MediaRecorder.AudioSource.VOICE_RECOGNITION);
                sourceName = sourceLabel(MediaRecorder.AudioSource.VOICE_RECOGNITION) + "(대신)";
            }
            if (rec == null) {
                error = "mic";
                deliver();
                return;
            }
            if (useStt) {
                recog = new Recog();
                if (!recog.start(this::sttDone)) error = recog.error;
            }
            try {
                rec.startRecording();
                if (rec.getRecordingState() != AudioRecord.RECORDSTATE_RECORDING) throw new IllegalStateException("not recording");
            } catch (Exception e) {
                error = "mic";
                try { rec.release(); } catch (Exception x) { /* 무시 */ }
                if (recog != null) recog.close();
                deliver();
                return;
            }
            running = true;
            thread = new Thread(this::loop, "aicall-mic");
            thread.start();
        }

        private void loop() {
            short[] buf = new short[RATE / 50];   // 20ms
            long t0 = SystemClock.elapsedRealtime();
            double noise = Double.MAX_VALUE;
            int loud = 0, quiet = 0, frames = 0, talk = 0;
            boolean speaking = false;
            while (running) {
                int n;
                try { n = rec.read(buf, 0, buf.length); } catch (Exception e) { error = "read"; break; }
                if (n < 0) { error = "read" + n; break; }
                if (n == 0) continue;
                frames++;
                double sum = 0;
                for (int i = 0; i < n; i++) sum += (double) buf[i] * buf[i];
                int level = (int) Math.sqrt(sum / n);
                if (level > maxLevel) maxLevel = level;
                byte[] chunk = new byte[n * 2];
                for (int i = 0; i < n; i++) {
                    chunk[2 * i] = (byte) (buf[i] & 0xff);
                    chunk[2 * i + 1] = (byte) ((buf[i] >> 8) & 0xff);
                }
                if (pcm.size() < MAX_PCM) pcm.write(chunk, 0, chunk.length);
                if (recog != null) recog.feed(chunk);
                // 말 시작·끝 찾기: 처음 0.3초로 주변 소음을 재고, 그보다 크게 3번(60ms) 이어지면 말 시작,
                // 1.2초(짧은 대답은 0.8초, 녹음으로 받을 때는 2.5초: 용건을 말하다 잠깐 쉬어도 끊지 않게) 조용하면 말 끝
                if (frames <= 15) noise = Math.min(noise, level);
                else if (!speaking && level < noise * 2) noise = noise * 0.97 + level * 0.03;
                double th = Math.max(noise * 3.0, 450);
                if (frames > 15 && level > th) { loud++; quiet = 0; if (speaking) talk++; } else { quiet++; loud = 0; }
                if (!speaking && loud >= 3) { speaking = true; voice = true; }
                long el = SystemClock.elapsedRealtime() - t0;
                if (speaking && quiet >= (useStt ? (talk < 35 ? 40 : 60) : 125)) break;   // 짧은 대답(0.7초 안쪽)은 0.8초, 긴 말은 1.2초 조용하면 끝
                if (!speaking && el > noSpeechMs) break;
                if (el > maxMs) break;
            }
            running = false;
            try { rec.stop(); } catch (Exception e) { /* 무시 */ }
            main.post(this::captureFinished);
        }

        private void captureFinished() {
            captureDone = true;
            try { rec.release(); } catch (Exception e) { /* 무시 */ }
            if (cancelled) return;
            if (recog == null || recog.done || !voice) {   // 말이 없었으면 인식 결과를 기다리지 않는다
                deliver();
                return;
            }
            recog.endAudio();
            resultWait = () -> { if (recog != null) recog.timeout(); };
            main.postDelayed(resultWait, 7000);
        }

        private void sttDone() {
            if (captureDone) deliver();   // 듣는 중에 인식기가 먼저 멈추면(오류) 말이 끝날 때까지 녹음은 계속한다
        }

        private void deliver() {
            if (delivered || cancelled) return;
            delivered = true;
            if (resultWait != null) main.removeCallbacks(resultWait);
            if (recog != null) {
                if (!recog.done) recog.close();
                if (error.isEmpty() && !recog.error.isEmpty()) error = recog.error;
            }
            main.post(onDone);
        }

        void cancel() {
            cancelled = true;
            running = false;
            if (resultWait != null) main.removeCallbacks(resultWait);
            if (recog != null) recog.close();
            if (thread == null) {
                try { if (rec != null) rec.release(); } catch (Exception e) { /* 무시 */ }
            }
        }

        ArrayList<String> texts() { return recog == null ? null : recog.texts; }

        boolean sttBroken() { return recog == null || recog.broken; }
    }

    // ---------- 한 통화(또는 대화 연습) ----------
    final class Session {
        final boolean practice;
        final String number, name;
        final long t0 = System.currentTimeMillis();
        final JSONObject set;
        final JSONObject diag = new JSONObject();
        final CallBrain brain;
        final ByteArrayOutputStream heard = new ByteArrayOutputStream();
        String speakerHow = "";
        boolean started, stopped, urgentSent, inCallShown;
        int sttOk, sttFail, maxLevel, turns;
        int sayNo;   // 말할 때마다 하나씩 늘린다: 끊긴 앞말의 늦은 '끝남' 소식이 다음 순서를 움직이지 않게
        int knownCount;   // 스팸으로 기억한 번호면 지난번까지 몇 번 왔나
        Turn turn;
        Runnable timeLimit;

        Session(boolean practice, String number, String name) {
            this.practice = practice;
            this.number = number;
            this.name = name;
            this.set = AiCall.settings(CallAssistService.this);
            JSONObject test = AiCall.sttTest(CallAssistService.this);
            boolean stt = sttPossible(CallAssistService.this) && !(test.has("ok") && !test.optBoolean("ok"));
            brain = new CallBrain(set.optString("owner"), set.optString("status"), name, !stt,
                Calendar.getInstance().get(Calendar.HOUR_OF_DAY), System.nanoTime());
            brain.setKeepsAudio(!stt || set.optBoolean("keepAudio", true));   // "녹음돼요?"에 사실대로(목소리 파일을 남기면 '녹음', 아니면 '적어 둔다')
            if (!practice) {   // 번호의 성격: 연락처면 광고로 끊지 않고, 기억한 스팸·070·국제전화면 더 빨리 알아본다
                SpamBook book = AiCall.spamBook(CallAssistService.this);
                boolean contact = name != null;
                SpamBook.Entry known = contact ? null : book.get(number);
                int risk = book.risk(number, contact);
                brain.setCaller(risk, known == null ? null : known.why, known == null ? 0 : known.count, contact);
                knownCount = known == null ? 0 : known.count;
                AiCall.put(diag, "risk", risk);
            }
            AiCall.put(diag, "answered", practice ? "practice" : answeredBy);
            AiCall.put(diag, "stt", stt ? "try" : (Build.VERSION.SDK_INT < 33 ? "old" : "off"));
            AiCall.put(diag, "tts", ttsReady ? "ok" : "none");   // 목소리 엔진이 없으면 녹음해 둔 문장만 말할 수 있다
            if (!practice) notifyNow(NOTI_LIVE, CH, "AI 비서가 통화 중이에요", who() + " 전화를 대신 받았어요", true, true);
        }

        String who() {
            return name != null ? name : (number != null && !number.isEmpty() ? number : "모르는 번호");
        }

        void begin() {
            if (stopped || started) return;
            started = true;
            timeLimit = () -> {
                if (stopped) return;
                stopTurn();
                say("통화가 길어져서 이만 끊을게요. 말씀하신 거 꼭 전해 드릴게요.", null, () -> hangUp("시간 초과"));
            };
            main.postDelayed(timeLimit, (practice ? 300 : set.optInt("maxSec", 150)) * 1000L);
            say(brain.greet(), brain.greetLine(), this::listen);
        }

        void say(String text, String line, Runnable next) { say(text, line, next, false); }

        void say(String text, String line, Runnable next, boolean slow) {
            if (stopped) return;
            live("말하는 중");
            boolean media = practice || "media".equals(set.optString("out"));
            File clip = set.optBoolean("useClips", true) && line != null ? AiCall.clip(CallAssistService.this, line) : null;
            final int my = ++sayNo;   // 시간 초과 인사처럼 말하는 도중에 새 말을 하면, 끊긴 앞말의 next(다시 듣기)는 버린다
            Runnable go = () -> { if (!stopped && my == sayNo) next.run(); };
            if (text == null || text.trim().isEmpty()) {   // 녹음된 광고처럼 말없이 끊을 때
                main.post(go);
                return;
            }
            if (clip != null && clip.isFile() && clip.length() > 1000) playClip(clip, text, set, media, slow, go);
            else speakTts(text, set, media, slow, go);
        }

        void listen() {
            if (stopped) return;
            boolean record = brain.isRecordMode();
            live(record ? "녹음 중" : "듣는 중");
            final Turn[] t = new Turn[1];
            t[0] = new Turn(!record, brain.turns == 0 ? 9000 : 7000, record ? 30000 : 15000, sourceFor(set.optString("src")), () -> turnDone(this, t[0]));
            turn = t[0];
            t[0].start();
            AiCall.put(diag, "src", t[0].sourceName);
        }

        void stopTurn() {
            if (turn != null) turn.cancel();
            turn = null;
        }

        void hangUp(String reason) {
            if (stopped) return;
            if (!practice) endCall();
            finish(reason);
        }

        void finish(String reason) {
            if (stopped) return;
            stopped = true;
            if (timeLimit != null) main.removeCallbacks(timeLimit);
            stopTurn();
            stopVoice();
            if (!practice) {
                volumesBack();
                speakerReset();
                wakeOff();
            }
            session = null;
            JSONObject rec = new JSONObject();
            AiCall.put(rec, "t", t0);
            AiCall.put(rec, "sec", (System.currentTimeMillis() - t0) / 1000);
            AiCall.put(rec, "number", number == null ? "" : number);
            AiCall.put(rec, "name", name == null ? "" : name);
            AiCall.put(rec, "practice", practice);
            AiCall.put(rec, "summary", brain.summary());
            AiCall.put(rec, "urgent", brain.urgent);
            AiCall.put(rec, "callback", brain.callback);
            AiCall.put(rec, "later", brain.later);
            AiCall.put(rec, "sales", brain.sales);
            AiCall.put(rec, "spam", brain.sales || brain.phishing);
            if (brain.spamWhy != null) AiCall.put(rec, "spamWhy", brain.spamWhy);
            AiCall.put(rec, "phishing", brain.phishing);
            AiCall.put(rec, "money", brain.money);
            if (!practice) AiCall.put(rec, "kind", SpamBook.kindLabel(SpamBook.kind(number)));
            if (knownCount > 0) AiCall.put(rec, "known", knownCount);
            AiCall.put(rec, "mode", brain.isRecordMode() ? "record" : "stt");
            AiCall.put(rec, "end", reason);
            JSONArray tr = new JSONArray();
            for (String[] x : brain.transcript) {
                JSONObject o = new JSONObject();
                AiCall.put(o, "who", x[0]);
                AiCall.put(o, "text", x[1]);
                tr.put(o);
            }
            AiCall.put(rec, "transcript", tr);
            JSONArray audio = new JSONArray();
            boolean keep = brain.isRecordMode() || set.optBoolean("keepAudio", true);   // 녹음으로 받은 통화는 그 녹음이 곧 용건이라 항상 남긴다
            if (keep && heard.size() > RATE) {   // 상대 목소리를 WAV로 남긴다(0.5초 넘을 때만)
                String file = "call-" + t0 + ".wav";
                try {
                    AiCall.writeWav(new File(AiCall.dir(CallAssistService.this), file), heard.toByteArray(), RATE);
                    audio.put(file);
                } catch (Exception e) { AiCall.put(diag, "saveError", e.getClass().getSimpleName()); }
            }
            AiCall.put(rec, "audio", audio);
            AiCall.put(diag, "level", maxLevel);
            AiCall.put(diag, "sttOk", sttOk);
            AiCall.put(diag, "sttFail", sttFail);
            AiCall.put(diag, "turns", turns);
            AiCall.put(rec, "diag", diag);
            AiCall.addLog(CallAssistService.this, rec);
            if (!practice && number != null && !number.trim().isEmpty() && name == null) {   // 번호를 기억한다(연락처에 있는 사람은 빼고)
                if (brain.spamWhy != null) AiCall.rememberSpam(CallAssistService.this, number, brain.spamWhy);
                else if (brain.turns == 0 && brain.messages.isEmpty() && (System.currentTimeMillis() - t0) < 10000 && "통화가 끊김".equals(reason)) {
                    AiCall.spamHint(CallAssistService.this, number, "silent");   // 받자마자 말없이 끊었다(자동 발신기에 흔하다): 두 번이면 기억
                }
            }
            cancelNoti(NOTI_LIVE);
            if (!practice) {
                String title, text = brain.summary();
                String ch = CH;
                if (brain.phishing) {
                    ch = CH_URGENT;
                    title = "보이스피싱 의심 전화 · " + who();
                    text = "돈을 보내거나 앱을 깔거나 인증번호를 알려 주지 마세요. 의심되면 112에 신고하세요. — " + text;
                } else if (brain.money) {
                    ch = CH_URGENT;
                    title = "돈 얘기가 있었어요 · " + who();
                    text = "가족이나 아는 사람이라고 해도 꼭 직접 확인하세요. — " + text;
                } else if (brain.urgent) {
                    ch = CH_URGENT;
                    title = "급한 전화 · " + who();
                } else if (brain.sales) {
                    title = (brain.spamWhy != null ? brain.spamWhy : "광고") + " 전화 · " + who();
                } else {
                    title = "AI가 받은 전화 · " + who();
                }
                notifyNow(NOTI_DONE, ch, title, text, false, false);
            }
            setLive(null, practice ? "연습 끝" : "통화 끝 · " + reason);
        }

        void live(String phase) { setLive(this, phase); }
    }

    /** Turn이 끝나면 부르는 곳(세션 안에서 쓰려고 익명 클래스를 피한다) */
    private void turnDone(Session s, Turn t) {
        if (s.stopped || s.turn != t) return;
        s.turn = null;
        s.turns++;
        s.maxLevel = Math.max(s.maxLevel, t.maxLevel);
        if (s.heard.size() < MAX_PCM) {
            byte[] b = t.pcm.toByteArray();
            s.heard.write(b, 0, Math.min(b.length, MAX_PCM - s.heard.size()));
        }
        if (!t.error.isEmpty()) AiCall.put(s.diag, "lastError", t.error);
        if (t.error.startsWith("mic")) {   // 마이크를 못 쓰면 더 할 수 있는 게 없다
            AiCall.put(s.diag, "mic", "fail");
            s.say("죄송해요, 지금은 말씀을 들을 수가 없어요. 전화 왔었다고 전해 드릴게요.", "bye_none", () -> s.hangUp("마이크 막힘"));
            return;
        }
        CallBrain.Reply r;
        if (s.brain.isRecordMode()) {
            r = s.brain.recordDone(t.voice);
        } else {
            ArrayList<String> texts = t.texts();
            String best = null;
            if (texts != null) for (String x : texts) if (x != null && !x.trim().isEmpty()) { best = x; break; }
            if (best != null) {
                s.sttOk++;
                AiCall.put(s.diag, "stt", "ok");
                r = s.brain.heard(best);
            } else if (t.voice) {   // 사람 목소리는 들렸는데 글자로 못 바꿨다
                s.sttFail++;
                if (t.sttBroken() || s.sttFail >= 2) {
                    AiCall.put(s.diag, "stt", "fail");
                    // 스피커가 켜진(또는 연습) 상태에서도 한 번도 못 알아들었으면 다음 통화부터는 처음부터 녹음으로 받는다(시험을 다시 하면 풀린다).
                    // 스피커가 꺼져 상대 목소리가 작았던 통화는 인식기 탓이 아니라서 다음 통화 방식을 바꾸지 않는다
                    if (s.sttOk == 0 && (s.practice || speakerIsOn())) {
                        JSONObject o = new JSONObject();
                        AiCall.put(o, "ok", false);
                        AiCall.put(o, "auto", true);
                        AiCall.put(o, "why", (s.practice ? "대화 연습" : "통화") + " 중에 말을 글자로 바꾸지 못했어요" + (t.error.isEmpty() ? "" : " (" + t.error + ")"));
                        AiCall.put(o, "t", System.currentTimeMillis());
                        AiCall.prefs(this).edit().putString("sttTest", o.toString()).apply();
                    }
                    s.say(s.brain.switchToRecord(), "rec_switch", s::listen);
                    return;
                }
                r = s.brain.notUnderstood();
            } else {
                r = s.brain.silence();
            }
        }
        if (s.brain.urgent && !s.urgentSent && !s.practice) {
            s.urgentSent = true;
            if (s.brain.money) notifyNow(NOTI_URGENT, CH_URGENT, "급하다며 돈 얘기를 해요 · " + s.who(), "꼭 직접 확인하세요. — " + s.brain.summary(), false, false);
            else notifyNow(NOTI_URGENT, CH_URGENT, "급한 전화예요 · " + s.who(), s.brain.summary(), false, false);
        }
        final CallBrain.Reply reply = r;
        // 상대가 못 들었거나(다시 소개), AI가 못 알아들었거나, 소리가 안 가는 것 같을 때는 조금 천천히 또박또박
        boolean slow = "repeat".equals(reply.kind) || "again".equals(reply.kind) || "hello2".equals(reply.kind);
        s.say(reply.say, reply.line, reply.end ? () -> s.hangUp("AI가 인사하고 끊음") : s::listen, slow);
    }

    // ---------- 음성 인식 연결 시험 ----------
    private final class SelfTest {
        final long t0 = System.currentTimeMillis();
        Recog recog;
        Thread feeder;
        boolean finished;
        Runnable timeout;
        String engineTried = "";

        void start() {
            setLiveTest("시험 문장을 만드는 중", null);
            if (Build.VERSION.SDK_INT < 33) { result(false, "", "안드로이드 13 이상에서만 통화 중 음성 인식을 할 수 있어요"); return; }
            if (!ttsReady) { result(false, "", "폰의 음성 엔진(TTS)이 아직 준비되지 않았어요"); return; }
            final File wav = new File(getCacheDir(), "stt-test.wav");
            if (wav.exists() && !wav.delete()) wav.deleteOnExit();
            final String id = "selftest" + (++uttNo);
            ttsDone.put(id, () -> main.postDelayed(() -> feedFile(wav), 200));
            Bundle p = new Bundle();
            try { tts.setLanguage(Locale.KOREAN); } catch (Exception e) { /* 무시 */ }
            int r = tts.synthesizeToFile(AiCall.TEST_TEXT, p, wav, id);
            if (r != TextToSpeech.SUCCESS) { ttsDone.remove(id); result(false, "", "시험 문장을 소리로 만들지 못했어요"); return; }
            timeout = () -> result(false, recog == null || recog.texts == null ? "" : String.valueOf(recog.texts), "시간 초과" + (recog == null ? "" : " " + recog.error));
            main.postDelayed(timeout, 25000);
        }

        void feedFile(File wav) {
            if (finished) return;
            short[] samples;
            try { samples = AiCall.readWavAs16k(wav); } catch (Exception e) { samples = null; }
            if (samples == null || samples.length < RATE / 2) { result(false, "", "시험 소리 파일을 읽지 못했어요"); return; }
            setLiveTest("음성 인식기에 시험 문장을 넣는 중", null);
            if (feeder != null) feeder.interrupt();   // 앞 시도에서 넣던 것은 멈춘다
            final Recog rg = new Recog();
            recog = rg;
            final byte[] audio = AiCall.toBytes(samples);
            if (!rg.start(this::recognized)) { result(false, "", "음성 인식기를 열지 못했어요 (" + rg.error + ")"); return; }
            engineTried = rg.engine[0];
            feeder = new Thread(() -> {   // 실제 말 속도로 넣는다(20ms씩). 이 시도의 인식기(rg)에만 넣는다
                try {
                    Thread.sleep(300);
                    for (int i = 0; i < audio.length && !rg.done; i += 640) {
                        rg.feed(Arrays.copyOfRange(audio, i, Math.min(audio.length, i + 640)));
                        Thread.sleep(20);
                    }
                    byte[] silence = new byte[640];
                    for (int i = 0; i < 50 && !rg.done; i++) { rg.feed(silence); Thread.sleep(20); }
                } catch (InterruptedException e) { return; }
                rg.endAudio();
            }, "aicall-selftest");
            feeder.start();
        }

        void recognized() {
            ArrayList<String> texts = recog == null ? null : recog.texts;
            String best = "";
            double score = 0;
            if (texts != null) for (String t : texts) {
                double s = AiCall.similar(t, AiCall.TEST_TEXT);
                if (s > score) { score = s; best = t; }
            }
            if (score >= 0.5) result(true, best, "");
            else if ("device".equals(engineTried) && !finished) {   // 기기 안 인식기로 안 되면 기본 인식기로 한 번 더
                AiCall.prefs(CallAssistService.this).edit().putString("sttEngine", "default").apply();
                engineTried = "default-retry";
                recog = null;
                feedFile(new File(getCacheDir(), "stt-test.wav"));
            } else {
                result(false, texts == null ? "" : String.join(" / ", texts), recog == null || recog.error.isEmpty() ? "알아듣지 못했어요" : "오류 " + recog.error);
            }
        }

        void result(boolean ok, String heard, String why) {
            if (finished) return;
            finished = true;
            if (timeout != null) main.removeCallbacks(timeout);
            if (recog != null) recog.close();
            if (feeder != null) feeder.interrupt();
            JSONObject o = new JSONObject();
            AiCall.put(o, "ok", ok);
            AiCall.put(o, "heard", heard);
            AiCall.put(o, "want", AiCall.TEST_TEXT);
            AiCall.put(o, "why", why);
            AiCall.put(o, "engine", AiCall.prefs(CallAssistService.this).getString("sttEngine", "device"));
            AiCall.put(o, "t", System.currentTimeMillis());
            AiCall.prefs(CallAssistService.this).edit().putString("sttTest", o.toString()).apply();
            selfTest = null;
            setLiveTest(ok ? "통화 중 음성 인식이 돼요" : "통화 중 음성 인식이 안 돼요 → 녹음으로 받아요", o);
        }

        void cancel() {
            if (finished) return;
            finished = true;
            if (timeout != null) main.removeCallbacks(timeout);
            if (recog != null) recog.close();
            if (feeder != null) feeder.interrupt();
            selfTest = null;
            setLiveTest("시험을 멈췄어요", null);
        }
    }

    // ---------- 화면에 보여 줄 실시간 상태 ----------
    private void setLive(Session s, String phase) {
        JSONObject o = new JSONObject();
        AiCall.put(o, "phase", phase);
        AiCall.put(o, "active", s != null && !s.stopped);
        AiCall.put(o, "t", System.currentTimeMillis());
        if (s != null) {
            AiCall.put(o, "practice", s.practice);
            AiCall.put(o, "who", s.who());
            JSONArray lines = new JSONArray();
            List<String[]> tr = s.brain.transcript;
            for (int i = Math.max(0, tr.size() - 12); i < tr.size(); i++) {
                JSONObject l = new JSONObject();
                AiCall.put(l, "who", tr.get(i)[0]);
                AiCall.put(l, "text", tr.get(i)[1]);
                lines.put(l);
            }
            AiCall.put(o, "lines", lines);
            AiCall.put(o, "mode", s.brain.isRecordMode() ? "record" : "stt");
        }
        AiCall.live = o.toString();
    }

    private void setLiveTest(String phase, JSONObject result) {
        JSONObject o = new JSONObject();
        AiCall.put(o, "phase", phase);
        AiCall.put(o, "active", result == null && selfTest != null);
        AiCall.put(o, "test", true);
        if (result != null) AiCall.put(o, "result", result);
        AiCall.put(o, "t", System.currentTimeMillis());
        AiCall.live = o.toString();
    }

    // ---------- 알림 ----------
    private void makeChannels() {
        try {
            NotificationManager nm = getSystemService(NotificationManager.class);
            if (nm == null) return;
            NotificationChannel a = new NotificationChannel(CH, "AI 전화 비서", NotificationManager.IMPORTANCE_DEFAULT);
            NotificationChannel b = new NotificationChannel(CH_URGENT, "AI 전화 비서 · 급한 전화", NotificationManager.IMPORTANCE_HIGH);
            b.enableVibration(true);
            nm.createNotificationChannel(a);
            nm.createNotificationChannel(b);
        } catch (Exception e) { /* 알림 없이도 동작 */ }
    }

    private void notifyNow(int id, String channel, String title, String text, boolean ongoing, boolean stopAction) {
        try {
            Intent open = new Intent(this, MainActivity.class).putExtra("aicall", true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
            PendingIntent pi = PendingIntent.getActivity(this, id, open, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
            Notification.Builder b = new Notification.Builder(this, channel)
                .setSmallIcon(android.R.drawable.sym_call_incoming)
                .setContentTitle(title)
                .setContentText(text)
                .setStyle(new Notification.BigTextStyle().bigText(text))
                .setContentIntent(pi)
                .setOngoing(ongoing)
                .setAutoCancel(!ongoing);
            if (stopAction) {
                Intent stop = new Intent(this, StopReceiver.class).setAction(ACTION_STOP);
                PendingIntent sp = PendingIntent.getBroadcast(this, 1, stop, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
                b.addAction(new Notification.Action.Builder(Icon.createWithResource(this, android.R.drawable.ic_menu_call), "AI 멈추고 내가 통화", sp).build());
            }
            NotificationManager nm = getSystemService(NotificationManager.class);
            if (nm != null) nm.notify(id, b.build());
        } catch (Exception e) { /* 알림 권한이 없으면 화면 기록으로만 */ }
    }

    private void cancelNoti(int id) {
        try {
            NotificationManager nm = getSystemService(NotificationManager.class);
            if (nm != null) nm.cancel(id);
        } catch (Exception e) { /* 무시 */ }
    }
}
EOF_SERVICE
# <<< AI 전화 비서 코드

# 5) 서명 열쇠(고정): 새 버전을 지우지 않고 덮어 설치할 수 있게 항상 같은 열쇠로 서명한다
base64 -d > "$A/app/pinpoint.jks" <<'EOF_KEY'
MIIKaAIBAzCCChIGCSqGSIb3DQEHAaCCCgMEggn/MIIJ+zCCBbIGCSqGSIb3DQEHAaCCBaMEggWf
MIIFmzCCBZcGCyqGSIb3DQEMCgECoIIFQDCCBTwwZgYJKoZIhvcNAQUNMFkwOAYJKoZIhvcNAQUM
MCsEFAWQaN9MIVs52TwreBAbGmjZq9kKAgInEAIBIDAMBggqhkiG9w0CCQUAMB0GCWCGSAFlAwQB
KgQQMJOv00epG/9TuaXbp54HdgSCBNDLx9MLoOtkh8dLSRhuJjQvUEwQBax3jDhNZpnTvTwOgYOY
Y+AI+/HwtIgcVbIya+E7g7mOnre6XzzbDc0r+WvyyuIpw4xJJJ5PihzcPL52v0ffLi24mv/MZP+8
jI5RmJ9fgC1SdqDHuqVmWwJLMHOb4KzZ2t+rwbCnBJ6eMmshYciAM0zgIO3PMV8ExReoKODJo//I
FOG8hf8HxB4trAZ5UzF5cIr/mHA2gGL/QtB/AujFfsEwOcM4FbiRah6ORvzn6UMH/2b30bWXC2T7
jbIWJEUYJeEQksljr+eG/SuaG7a+jGwT+ny+jq7vddqvKCIALW2sNZ1yOKiuousheKYv3wvf43Bu
rIBBsLDCgKXqjSn2oJlHDDQxIkOJm5g2SkTDDItxOFaEWhR35TClLnIYuYfQJUOJw4MtnIifTHwZ
u1VUJZoQgU9lkuKsugMbfPneBhbEdyeeTcFpju4k0jgQrXBtxf55ZoGI/3+aOALYUUH9IJf6eqFs
XB6dc8gJy4ZLw9k4UXOqcVbxmBtGi/4ra1JRXXqAWpzVACA+3dKSeZBdwUDFUYvAoHpffyg5IgJ+
67FyCpyyaD+BhhagaQK1GyXsfjACn9rh23HWXKVxAE9PPrz9IOLp7AFZh31iDfF2dQKdXP2aGgNg
xzzUhWrKNky5ePkL+6NB9vlGYuVGmmx6iDj/XwLTrY7LbkakrTUm9zKG51ad0FvZUlsZCXATIWji
9P8TtP0qcxBQGQJICwl4HSOWm+U6nFuAPdGJ19NxlQ8WhDYgdVAhxCyPFoL7JnlM+i5uq75S8YG3
VRRUkNQkd+4xYHWLk0ejIXGt5RH0Aai4L1Lkn66uBpl7NC/vXNTXkEV98VSPDYqqxOn9YGbYw0xZ
NfMabjAZp8pfNlyoV3MtFAGmtKVG8BcvfyJ55dwDlWXJYYJWAbuue0KKiVKyJwWn3KBB9R2ZX5X6
T1Fp8+DUreRmDDt7p+ByJyyIpYYSn66aislNwwZ74dXzRiB2XWpa/6PpMofNaEEcPh/oFEKYaLJr
+bBodovdB8A5qQzk5ByQzJWsoX2wktZGi1KUSAGLTFmoJ1kwnn2Unt83iZrNe6CzLov+vQXpjQW0
Wg81DoQ7bUkZoT7u6z3SRST90cTeb6F/jE2CHJEaAoEi/dPCQ7OxQtzKI/UC+hbd1XTu6On47RSB
erdqlx/SU+i30D2qvETrzmiijsX78/ZUeFakGjvVHOe+HeUZbmzN/OdMqZOC3ZKKc4K3SwXzLgMp
vewKAU3Hr4hAdz4Ok07Vf5ccn3Qplm3A2kUnoWOXSBtKjVGKR4DVL11CbkFBlEhAmJ19x6DnfGcG
tWhH4If+vsBAZauFTlC+R1L6Pify+qKXz6fOO7H96nVNiq11KhBsjadWEtU6xYWedDKOanLYSSa8
Vm9j+C91T6xn6eS3ev+0AhwBXN0O8f6SIq0PDCJSf093qaUky4Q2fH0RyUQatpYKCUxG9A12u5+Q
tIOBMMgDFehAQGXMJ1ASDfQcG0HYSwFIov9Bh66wTw1PWY6yXvmyMjMdEkYVSg4ZnbtZ2qgglYqA
GwqRNlS2XCcmRalmDpBr6S119OMdZ4uUK8MHGBum+L604RF8fwwwfhR5o5eI6n705j2nquWBa/n7
xTFEMB8GCSqGSIb3DQEJFDESHhAAcABpAG4AcABvAGkAbgB0MCEGCSqGSIb3DQEJFTEUBBJUaW1l
IDE3OTQ0OTg2NzI5NDQwggRBBgkqhkiG9w0BBwagggQyMIIELgIBADCCBCcGCSqGSIb3DQEHATBm
BgkqhkiG9w0BBQ0wWTA4BgkqhkiG9w0BBQwwKwQURTEs0gBR3mQi6+BnSIQaDkeqLIMCAicQAgEg
MAwGCCqGSIb3DQIJBQAwHQYJYIZIAWUDBAEqBBDWcOPHMx5LqNadeLswH+6cgIIDsPdwmAQYdaFi
S945KRwGJsqrmjg2vqRjWpbs5Wdl51ptVNJ6CJNmjvFMoW4C9kAAVcbbf4HM96xYbtCaVl/blq9/
HXeVMI48VvIS8V/fZyf0jDk5qNIwfl/ZwdoyJnUNRe3XFylAlE5IaBKL8Mx9ux1DTqj9XHBzFf71
Nyx0hjz0MHMwKpZXCBBVqvon6LP3wDAh1BjhzOY2ofXalC0blQ3w2r4kwClutopgzOCVSaCq5XiZ
Rnq1fWC/zcro/WjvExonQnyrvjQ7SBw2TKZxHTO6HldEu5YsEw86MagnVFAQ02c+/j2KFH/IRLKw
NK6o5cPCg/joJtlj1fbq+ORE4w5If1zR6naAeUxfjUm/iuK0d7RCIcIk+fvUiZr9Vgog+vd+dPSg
1ZgxKh+l2GDdvg2CoaodT4GkZu+HVrkdIZEY+eSJxBw3CtnwOJlec0D1NLMyFZKfEYxTQ3fJIH74
CQYJAXdeT06sqv2Q0aHHGBjtSTZg1Kk9i76FeiPowr4cCUsr85kaOZ2m+nFmZWwCtxDEheeT97LT
1hoa8SclLtZ9i6G2Wxdkqeygv2iPpOsSxxPnA8XklhzekKvZp10+BSw+LPTMdnwPDD0OTpPw8dkN
lDRL8uFgXsiyt1hFIApnTGIzWDTd8tkmSdvPxhrvPZ7TSj8VTnIMaSJIEBj+p6RtdpeF0+t2j23M
05I9ubfJqeXzvdsn6DguSuCMYxjC8q/gI8bKlI59R9xp6W32FkKxjhaoSdkQiP2YffvD2FrlMnjV
K7mLEeMLITBHGSyMYxAzyVXZyhpT1aIHYVN/bTq8jAlRinvUcFA79shzlwzS+qRJ48kUxUjwxi7s
Nq0a8VNbNigJQDmk0bI4M1VBaCmtLITVExbnnSNx4jQyguVGdTeuh+vRQzmAwZFogzkGo0ErHKkh
l11B+qVRAFVv/+hEqVe2HCAKO4E411KDhk2sAeHF0hWL++7MzBPRQme5T8B7yIqrQaUNM8cb3/B7
TOSU+kSaXbCcIgbLybYThCTKoSjJv+daMGdsk/Gofr7EzCbZHGoAOwFUlirPupQ1/vdbvhHOT6TE
A8fKwtwiNoZVYl0cmWgGmu6NG26vonW58l+mAGW0pRs2mfPPGUbnuESE5jtgwISVLqF9BRev3NO2
pDoznKnwQ3SBJ0CSPhqQ8bwug7kp1TjxC9UesJEmRsRDB7uVvUS5nftcngSTnu38V01SQ0Cle2A5
MMbwGMWd5q/9WCAFIZA+Ucyw0BaGk0FQME0wMTANBglghkgBZQMEAgEFAAQgP11npPXLsja+Q5H/
NmLXfSfIBEsQFgpLDxAHqe0o1wQEFF5j2gtCC4cBy+n1qia3m2rdjraTAgInEA==
EOF_KEY

# 6) 빌드
(cd "$A" && gradle --no-daemon --stacktrace assembleRelease)
cp "$A/app/build/outputs/apk/release/app-release.apk" pinpoint-radar.apk
echo "완성: pinpoint-radar.apk ($(du -h pinpoint-radar.apk | cut -f1))"
