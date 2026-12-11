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
def kstFmt = new java.text.SimpleDateFormat('MM/dd HH:mm')
kstFmt.setTimeZone(java.util.TimeZone.getTimeZone('Asia/Seoul'))
def builtAt = kstFmt.format(new Date())   // 만든 때(한국 시각): 앱 화면에 '앱 판 1.58 (12/11 12:30)'처럼 보인다

android {
    namespace 'com.pinpoint.radar'
    compileSdk 34

    defaultConfig {
        applicationId 'com.pinpoint.radar'
        minSdk 26
        targetSdk 34
        versionCode buildNo
        versionName "1.${buildNo} (${builtAt})"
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
    <uses-permission android:name="android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS" />
    <!-- AI가 통화를 맡은 동안만 켜는 포그라운드 서비스(안드로이드 17: 화면이 없는 앱의 소리·음량 조절은 이게 있어야 막히지 않는다) -->
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK" />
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
        <!-- 통화 중 음성 인식: 구글 음성 인식 및 합성 · 구글 앱 · Android System Intelligence(기본 인식기에 직접 연결할 때) -->
        <package android:name="com.google.android.tts" />
        <package android:name="com.samsung.SMT" />
        <package android:name="com.google.android.googlequicksearchbox" />
        <package android:name="com.google.android.as" />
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
        <!-- AI가 통화를 맡은 동안만: AI 목소리와 음량 조절이 안드로이드 17의 백그라운드 소리 제한에 막히지 않게 -->
        <service
            android:name=".CallAssistService$CallFgs"
            android:exported="false"
            android:foregroundServiceType="mediaPlayback" />
    </application>
</manifest>
EOF_MANIFEST

cat > "$A/app/src/main/res/values/strings.xml" <<'EOF_STRINGS'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">핀포인트</string>
    <string name="aicall_label">핀포인트 AI 전화 비서</string>
    <string name="aicall_desc">전화가 와서 정한 시간(기본 10초) 안에 받지 않으면 AI 비서가 대신 받아 용건을 듣고, 끝나면 요약을 알려 줍니다. AI는 첫마디에 AI 비서라고 밝힙니다. 삼성 통화 스크리닝 방식에서는 스크리닝 단추를 누르고, 그 화면에 뜬 상대 말을 읽고, 대답을 입력하는 데 이 권한이 필요합니다(폰 스피커는 켜지 않습니다). 폰 스피커 방식을 고르면 받기·스피커 단추를 누르는 데 씁니다. 화면 내용은 이 일에만 쓰고 어디로도 보내지 않습니다.</string>
</resources>
EOF_STRINGS

# AI 전화 비서 접근성 서비스 설정: 화면(통화 화면·알림)의 받기·스피커 버튼을 찾을 수 있게
cat > "$A/app/src/main/res/xml/aicall_service.xml" <<'EOF_A11Y'
<?xml version="1.0" encoding="utf-8"?>
<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android"
    android:description="@string/aicall_desc"
    android:accessibilityEventTypes="typeWindowStateChanged"
    android:accessibilityFeedbackType="feedbackGeneric"
    android:accessibilityFlags="flagRetrieveInteractiveWindows|flagReportViewIds"
    android:canRetrieveWindowContent="true"
    android:canPerformGestures="true"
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
    private String chatWho = "", chatAs = "unknown";   // 글자 연습의 건 사람(Gemini에게 알려 준다)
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
        if (enginePreview != null) enginePreview.shutdown();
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
        safePut(o, "gem", AiCall.gemState(MainActivity.this));
        safePut(o, "running", CallAssistService.instance != null);
        safePut(o, "api", Build.VERSION.SDK_INT);
        safePut(o, "maker", Build.MANUFACTURER);
        safePut(o, "sttPossible", CallAssistService.sttPossible(this));
        safePut(o, "sttInfo", CallAssistService.sttInfo(this));   // 음성 인식이 안 될 때 원인 찾기용
        safePut(o, "sttTest", AiCall.sttTest(this));
        safePut(o, "settings", AiCall.settings(this));
        safePut(o, "uplinkFails", AiCall.prefs(this).getInt("uplinkFails", 0));   // 폰 스피커 방식에서 상대가 AI 목소리를 못 들은 통화 수(이어서)
        safePut(o, "voiceScan", VoiceScan.last(this));                              // 남자 목소리 찾기 결과
        safePut(o, "version", appVersionName());                                     // 앱 판(새 판이 깔렸는지)
        safePut(o, "battOk", batteryFree());                                         // 배터리 최적화에서 빠졌나(삼성이 재우지 않게)
        return o;
    }

    private String appVersionName() {
        try {
            return getPackageManager().getPackageInfo(getPackageName(), 0).versionName;
        } catch (Exception e) {
            return "";
        }
    }

    private boolean batteryFree() {
        try {
            android.os.PowerManager pm = (android.os.PowerManager) getSystemService(POWER_SERVICE);
            return pm != null && pm.isIgnoringBatteryOptimizations(getPackageName());
        } catch (Exception e) {
            return false;
        }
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
    private TextToSpeech enginePreview;          // 기본이 아닌 엔진의 목소리 들어 보기용
    private String enginePreviewName = "";
    private boolean enginePreviewReady;

    private void previewWith(TextToSpeech t, String text, String voice, double pitch, double rate) {
        try {
            if (voice != null && !voice.isEmpty() && t.getVoices() != null) {
                for (Voice v : t.getVoices()) if (voice.equals(v.getName())) { t.setVoice(v); break; }
            } else {
                t.setLanguage(Locale.KOREAN);
            }
            t.setPitch((float) Math.max(0.5, Math.min(2.0, pitch)));
            t.setSpeechRate((float) Math.max(0.5, Math.min(2.0, rate)));
            String s = text == null ? "" : text.trim();
            if (s.isEmpty()) s = "여보세요? 지금 전화를 대신 받은 AI 비서예요.";
            t.speak(CallBrain.speakable(s.length() > 300 ? s.substring(0, 300) : s), TextToSpeech.QUEUE_FLUSH, null, PREVIEW);
        } catch (Exception e) {
            toast("이 목소리로 말하지 못했어요");
        }
    }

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
            CallAssistService.settingsChanged();   // 목소리 엔진이 바뀌었으면 통화 비서도 바꾼다
            return AiCall.settings(MainActivity.this).toString();
        }

        // 남자 목소리 찾기: 한국어 목소리마다 한 문장을 만들어 높이를 잰다(20~60초). 결과 {ok, voices:[{name, engine, engineLabel, local, f0, gender}]}
        @JavascriptInterface
        public void aiCallVoiceScan(final String id) {
            if (!VoiceScan.start(MainActivity.this, res -> reply(id, res))) {
                JSONObject busy = new JSONObject();
                safePut(busy, "ok", false);
                safePut(busy, "error", "busy");
                reply(id, busy);
            }
        }

        // 목소리 들어 보기(엔진까지): 기본이 아닌 엔진(예: 구글)의 목소리는 그 엔진으로 따로 말한다
        @JavascriptInterface
        public void aiCallPreviewE(final String text, final String voice, final String engine, final double pitch, final double rate) {
            final String def = VoiceScan.defaultEngine(MainActivity.this);
            if (engine == null || engine.isEmpty() || engine.equals(def)) {
                aiCallPreview(text, voice, pitch, rate);
                return;
            }
            runOnUiThread(() -> {
                if (enginePreview != null && engine.equals(enginePreviewName) && enginePreviewReady) {
                    previewWith(enginePreview, text, voice, pitch, rate);
                    return;
                }
                if (enginePreview != null) {
                    try { enginePreview.shutdown(); } catch (Exception e) { /* 무시 */ }
                }
                enginePreviewName = engine;
                enginePreviewReady = false;
                final TextToSpeech[] box = new TextToSpeech[1];
                try {
                    box[0] = new TextToSpeech(MainActivity.this, st -> runOnUiThread(() -> {
                        if (box[0] != enginePreview) return;
                        if (st != TextToSpeech.SUCCESS) {
                            toast("이 목소리 엔진을 쓸 수 없어요");
                            return;
                        }
                        enginePreviewReady = true;
                        previewWith(box[0], text, voice, pitch, rate);
                    }), engine);
                    enginePreview = box[0];
                } catch (Exception e) {
                    toast("이 목소리 엔진을 쓸 수 없어요");
                }
            });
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

        // 설정 화면 열기: a11y 접근성 · app 앱 정보(안드로이드 13+ '제한된 설정 허용') · callset 전화 앱의 통화 설정(통화 스크리닝 켜기)
        @JavascriptInterface
        public void aiCallOpen(final String what) {
            runOnUiThread(() -> {
                try {
                    if ("battery".equals(what)) {   // "배터리 사용량 최적화를 중지할까요?" 창. 안 되면 앱 정보(배터리 → 제한 없음)
                        try {
                            startActivity(new Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:" + getPackageName())));
                        } catch (Exception e) {
                            startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", getPackageName(), null)));
                            toast("배터리 → 제한 없음을 골라 주세요");
                        }
                        return;
                    }
                    Intent i = "app".equals(what)
                        ? new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", getPackageName(), null))
                        : "callset".equals(what) ? new Intent("android.telecom.action.SHOW_CALL_SETTINGS")
                        : new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS);
                    startActivity(i);
                } catch (Exception e) {
                    toast("callset".equals(what) ? "통화 설정을 열지 못했어요. 전화 앱 → ⋮ → 설정에서 찾아 주세요" : "설정 화면을 열지 못했어요. 설정 앱에서 직접 찾아 주세요");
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
            runOnUiThread(() -> {
                if (tts != null) tts.stop();
                if (enginePreview != null) enginePreview.stop();
            });
        }

        // 통화 기록(최근 40개)
        @JavascriptInterface
        public String aiCallLog() {
            return AiCall.log(MainActivity.this).toString();
        }

        @JavascriptInterface
        public void aiCallClearLog() {
            AiCall.clearLog(MainActivity.this);
            AiCall.clearTrace(MainActivity.this);
        }

        // 최근 진행 기록(전화가 울린 뒤 앱이 본 것 · 한 것, 최근 160줄)
        @JavascriptInterface
        public String aiCallTrace() {
            return AiCall.traceJson(MainActivity.this).toString();
        }

        // 글을 클립보드에 넣는다(진행 기록을 채팅에 붙여 넣어 보내려고). 성공하면 true
        @JavascriptInterface
        public boolean aiCallCopy(String text) {
            try {
                android.content.ClipboardManager cm = (android.content.ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
                if (cm == null || text == null) return false;
                cm.setPrimaryClip(ClipData.newPlainText("핀포인트 진행 기록", text.length() > 60000 ? text.substring(text.length() - 60000) : text));
                return true;
            } catch (Exception e) {
                return false;
            }
        }

        // 앱 판(예: 1.58 (12/11 12:30))
        @JavascriptInterface
        public String appVersion() {
            return appVersionName();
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

        // AI가 "곧 전화드린대요"라고 전하고 인사한 뒤 끊는다
        @JavascriptInterface
        public void aiCallSoon() {
            CallAssistService.soonAll();
        }

        // 연락처에 저장된 이름으로 AI가 부를 말("병장님", "어머님", "김민수 님"). 부르지 않으면 ""
        @JavascriptInterface
        public String aiCallAddress(String name) {
            String a = CallBrain.addressOf(name, AiCall.settings(MainActivity.this).optString("owner"));
            return a == null ? "" : a;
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
                    chatWho = who == null ? "" : who;
                    chatAs = as;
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

        // 글자로 대화 연습(Gemini 키가 있으면 Gemini가 대답한다): 결과는 콜백으로 {say, end, kind, by: gemini|rules, ms, model, why}
        @JavascriptInterface
        public void aiCallChatAI(final String id, final String cmd, final String text) {
            new Thread(() -> {
                JSONObject res;
                try {
                    res = chatAI(cmd, text);
                } catch (Throwable e) {
                    res = new JSONObject();
                    safePut(res, "ok", false);
                    safePut(res, "error", e.getClass().getSimpleName());
                }
                reply(id, res);
            }).start();
        }

        // 대화 규칙으로 먼저 대답을 짓고, Gemini 키가 있으면 지금까지의 대화를 보여 주고 Gemini의 대답으로 바꾼다
        private JSONObject chatAI(String cmd, String text) throws Exception {
            JSONObject r = new JSONObject(aiCallChat(cmd, text));
            safePut(r, "by", "rules");
            if ("start".equals(cmd) || "ended".equals(r.optString("kind"))) return r;   // 첫인사 · 이미 끝난 연습은 규칙 그대로
            String key = AiCall.gemKey(MainActivity.this);
            JSONObject set = AiCall.settings(MainActivity.this);
            if (key.isEmpty() || !set.optBoolean("gem", true) || r.optString("say").isEmpty()) return r;
            String rulesSay = r.optString("say");
            List<String[]> talk = new ArrayList<>();
            boolean disclosed = false;
            Gem.Ctx c = new Gem.Ctx();
            synchronized (MainActivity.this) {
                if (chat == null) return r;
                List<String[]> tr = chat.transcript;
                int lastAi = -1;
                for (int i = tr.size() - 1; i >= 0; i--) if ("ai".equals(tr.get(i)[0])) { lastAi = i; break; }
                for (int i = 0; i < tr.size(); i++) {
                    String[] x = tr.get(i);
                    if (i == lastAi && x[1].equals(rulesSay)) continue;   // 방금 규칙이 지은 대답은 빼고 보여 준다
                    boolean ai = "ai".equals(x[0]);
                    if (ai && x[1].contains("AI")) disclosed = true;
                    talk.add(new String[]{ai ? "나" : "상대", x[1]});
                }
                c.owner = set.optString("owner");
                c.status = set.optString("status");
                c.caller = chatWho;
                String ad = chat.addressForAi();
                c.callAs = ad == null ? "" : ad;
                c.numberKind = chatWho.isEmpty() ? ("voip".equals(chatAs) ? "인터넷 전화(070)" : "intl".equals(chatAs) ? "국제전화" : "") : "";
                c.knownSpam = "known".equals(chatAs) ? "광고" : "";
                c.viaScreen = false;
                c.hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY);
            }
            Gem.Answer a = Gem.ask(Gem.HTTP, key, AiCall.gemModel(MainActivity.this), c, talk, disclosed, 9000);
            if (a.ok) AiCall.setGemModel(MainActivity.this, a.model);
            AiCall.gemStatus(MainActivity.this, a);
            if (!a.ok) {
                safePut(r, "why", a.why());
                return r;
            }
            JSONObject o;
            synchronized (MainActivity.this) {
                if (chat == null) return r;
                chat.swapAi(rulesSay, a.say);
                chat.setEnded(a.end || a.scam);
                if (!a.spam && !a.scam && !a.end) chat.notSales();
                chat.mergeAi(a.urgent, a.callback, a.spam, a.scam);
                o = chatReply(a.say, a.end || a.scam, "llm");
                if (!a.memo.isEmpty()) safePut(o, "summary", chat.summaryWith(a.memo, false, false, false, false));
            }
            safePut(o, "by", "gemini");
            safePut(o, "ms", a.ms);
            safePut(o, "model", a.model);
            return o;
        }

        // Gemini 키 저장(빈 글이면 지운다). 돌려줌: {ok, has, tail, model, last}
        @JavascriptInterface
        public String aiCallGemKey(String key) {
            boolean ok = AiCall.setGemKey(MainActivity.this, key);
            JSONObject o = AiCall.gemState(MainActivity.this);
            safePut(o, "ok", ok);
            return o.toString();
        }

        // Gemini 연결 시험: 짧은 통화 한 줄로 물어본다. 결과는 콜백으로 {ok, model, ms, say, why, detail}
        @JavascriptInterface
        public void aiCallGemTest(final String id) {
            new Thread(() -> {
                JSONObject o = new JSONObject();
                try {
                    JSONObject set = AiCall.settings(MainActivity.this);
                    Gem.Ctx c = new Gem.Ctx();
                    c.owner = set.optString("owner");
                    c.status = set.optString("status");
                    c.viaScreen = false;
                    c.hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY);
                    List<String[]> talk = new ArrayList<>();
                    talk.add(new String[]{"상대", "여보세요? 혹시 지금 통화 괜찮으세요?"});
                    Gem.Answer a = Gem.ask(Gem.HTTP, AiCall.gemKey(MainActivity.this), AiCall.gemModel(MainActivity.this), c, talk, false, 12000);
                    if (a.ok) AiCall.setGemModel(MainActivity.this, a.model);
                    AiCall.gemStatus(MainActivity.this, a);
                    safePut(o, "ok", a.ok);
                    safePut(o, "model", a.model);
                    safePut(o, "ms", a.ms);
                    safePut(o, "say", a.say);
                    safePut(o, "why", a.why());
                    safePut(o, "detail", a.detail);
                } catch (Throwable e) {
                    safePut(o, "ok", false);
                    safePut(o, "why", "앱 오류(" + e.getClass().getSimpleName() + ")");
                }
                reply(id, o);
            }).start();
        }
    }
}
EOF_JAVA

# >>> AI 전화 비서 코드(aicall/src에서 embed.py로 채움: 대화 규칙 CallBrain · 스팸 번호 수첩 SpamBook · 설정·기록 AiCall · 통화 스크리닝 화면 ScreenChat · 통화 스크리닝 대화 진행 ScreenDriver · 목소리 높이 Pitch · 남자 목소리 찾기 VoiceScan · 접근성 서비스 CallAssistService)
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
        "(선생님|교수님|사장님|대표님|팀장님|과장님|부장님|차장님|대리님|실장님|원장님|목사님|신부님|스님|이사님|회장님|코치님|감독님|작가님|선배님|" + Ranks.ALT_NIM + ")$");
    /** 군대 계급: "김민호병장님" → "병장님", "김상병" → "김 상병님"(계급 뒤에 '님') */
    static final class Ranks {
        static final String ALT = "(이병|일병|상병|병장|하사|중사|상사|원사|준위|소위|중위|대위|소령|중령|대령|준장|소장|중장|대장)님?";
        static final String ALT_NIM = "(이병|일병|상병|병장|하사|중사|상사|원사|준위|소위|중위|대위|소령|중령|대령|준장|소장|중장|대장)님";
        static final Pattern TAIL = Pattern.compile("^([가-힣]{1,4}?)\\s*" + ALT + "$");
    }

    static String callName(String raw) {
        String c = raw == null ? "" : raw.replaceAll("\\(.*?\\)|\\[.*?\\]|<.*?>", " ");
        c = clean(c).replaceAll("[,.?!~]", " ").replaceAll("\\s+", " ").trim();
        if (c.isEmpty()) return null;
        if (KIN.matcher(c).matches() || RELATION.matcher(c).matches()) return c;
        if (BUSINESS.matcher(c).find() || !c.matches("[가-힣 ]+")) return null;
        String[] parts = c.split(" ");
        String last = parts[parts.length - 1];
        if (KIN.matcher(last).matches() || RELATION.matcher(last).matches()) return last;
        // 직함·계급: 성명(세 글자 넘게)까지 붙여 부르면 딱딱해서 호칭만, 성·과목처럼 짧은 앞말은 저장한 대로 둔다
        // "김민호병장님"·"김민호 병장" → "병장님", "김철수 팀장님" → "팀장님", "김상병" → "김 상병님", "김 교수님"·"수학 선생님"·"박선생님"은 그대로
        Matcher rk = Ranks.TAIL.matcher(parts.length >= 2 ? parts[parts.length - 2] + last : last);
        if (rk.matches() && !rk.group(1).isEmpty()) {
            String rank = rk.group(2).endsWith("님") ? rk.group(2) : rk.group(2) + "님";
            return rk.group(1).length() >= 3 ? rank : rk.group(1) + " " + rank;
        }
        Matcher tm = TITLE.matcher(last);
        if (tm.find()) {
            String title = tm.group(1);
            String before = (parts.length >= 2 && last.equals(title) ? parts[parts.length - 2] : "") + last.substring(0, last.length() - title.length());
            if (before.length() >= 3) return title;
            if (parts.length >= 2 && last.equals(title)) {
                String two = parts[parts.length - 2] + " " + last;
                return two.length() <= 9 ? two : title;
            }
            return last;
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
        "(다시|나중에|이따|이따가|좀\\s*있다가?)\\s*(전화|연락)\\s*(할게|할께|하겠|드릴게|드릴께|드리겠|할거|할 거)|다시\\s*걸게|다시\\s*걸께|나중에\\s*걸게|다시\\s*걸겠"
            + "|(나중에|이따가?|좀\\s*있다가?|그럼)\\s*다시\\s*(할게|할께|하겠|해\\s*볼게|해\\s*볼께)");
    private static final Pattern CALLBACK = Pattern.compile(
        "(전화|연락|문자)\\s*(좀\\s*)?(해\\s*(줘|달|주|라|라고)|줘|주|달|부탁|바래|바란|하래|하라|드리|해요)|문자\\s*(좀\\s*)?보내\\s*(줘|달|주|라)|다시\\s*전화|콜백");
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
    private static final String KIN_ALT = "엄마|아빠|어머니|아버지|어머님|아버님|외할머니|외할아버지|할머니|할아버지|누나|언니|형|오빠|동생|여보|자기|이모|고모|삼촌|외삼촌|친구|선배|후배";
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
    private static final Pattern HELLO = Pattern.compile("^(네[\\s,.]*)?(여보세요|여보세여|안녕하세요|안녕|hello|hi|hey)([\\s,.?!~]*(여보세요|안녕하세요|hello|hi))?[\\s,.?!~]*$");   // 영어 인사도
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
    // 돈 얘기: "돈 좀 (급하게) 빌려", "50만 원만 보내", "계좌는 문자로" — 사이에 낱말 하나쯤 끼어도
    private static final Pattern MONEY = Pattern.compile("돈\\s*(좀|이|을)?\\s*([가-힣]{1,4}\\s+)?(보내|부쳐|빌려|입금|넣어|꿔)"
        + "|[0-9일이삼사오육칠팔구십백천만]+\\s*원\\s*(만|정도|쯤|만큼)?\\s*([가-힣]{1,4}\\s+)?(보내|부쳐|빌려|입금|넣어|꿔)|송금|이체|입금|계좌\\s*(번호|로|에|는|를|좀)");
    private static final Pattern PHONE_NO = Pattern.compile("(0\\d{1,2})[\\s-]?(\\d{3,4})[\\s-]?(\\d{4})");
    private static final Pattern QUOTE_END = Pattern.compile("^(.+(냐|니|래|재|자|라|다|대|까)고)$");   // "몇 시냐고"
    // 말이 이어지는 끝("…바뀌어서요", "…인데요", "…그대로고요"): 사람은 "네네" 하고 기다린다("…다고요"처럼 힘줘 되묻는 말은 빼고)
    private static final Pattern CONTINUES = Pattern.compile("(어서요|아서요|해서요|여서요|라서요|는데요|은데요|인데요|던데요|거든요|잖아요|고요|구요)$");
    // "내일 두 시 괜찮으신지 여쭤보려고요": 물을 내용까지 말했으면 말이 끝난 것
    private static final Pattern ASKS_SOMETHING = Pattern.compile("괜찮으신지|되시는지|가능하신지|되는지|괜찮은지|있으신지|계신지|하시는지|오시는지|맞는지");
    private static final Pattern QUOTE_YO = Pattern.compile("(다|라|냐|자|래|대|까)고요$");
    private static final Pattern FILLER = Pattern.compile(
        "^((아|어|음|네|예|응|그|저|저기|저기요|참|또|야|얘|그리고|그리고\\s*또|그러니까|그러니깐|그럼|그러면|근데|그런데|아무튼|있잖아|있잖아요|뭐냐|그게"
        + "|아\\s*그래|그래|그래요|그렇구나|그렇군요|아\\s*그렇구나|아\\s*진짜|진짜|여보세요)[\\s,.?!~]+)+");
    // 되짚을 때 상대가 말한 '나·내가'를 AI가 따라 하지 않는다("나 오늘 늦는다고 전해 줘" → "오늘 늦는다고요?")
    private static final Pattern SELF_SUBJ = Pattern.compile("^(나|난|내가|저|전|제가|우리|우리가)\\s+");
    // 되짚는 말 앞의 자기소개 마디: "김민수인데요 ", "민준이 회사 동료인데요, ", "택배 기사입니다 "
    private static final Pattern INTRO_CLAUSE = Pattern.compile("^((저|나)\\s+)?[가-힣 ]{1,14}?(인데요|인데|입니다|이에요|예요|이고요|이구요)[,.]?\\s+");
    private static final Pattern KIN = Pattern.compile(
        "^(엄마|아빠|어머니|아버지|어머님|아버님|할머니|할아버지|외할머니|외할아버지|친할머니|친할아버지|누나|언니|형|오빠|동생|여보|자기|이모|고모|삼촌|외삼촌|큰아빠|작은아빠|큰엄마|작은엄마)$");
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
    private boolean record, keepsAudio = true, echoCheck = true;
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

    private boolean repeat, ownerSoon;
    private String callAs;   // 내가 정한 부르는 말(앱의 '사람마다 다르게'). 있으면 연락처 이름 대신 이것으로 부른다

    /** 내가 정한 부르는 말: "병장님" → "아, 병장님이시죠?" (비우면 연락처 이름에 맞춰 부른다) */
    void setCallAs(String s) { callAs = cleanCallAs(s); }

    /** 부르는 말 다듬기: 글자·숫자·띄어쓰기만, 20자까지, 끝에 "이시죠"를 적었으면 뗀다 */
    static String cleanCallAs(String s) {
        if (s == null) return null;
        String t = s.replaceAll("[^\\p{L}\\p{N} ]", " ").replaceAll("\\s+", " ").trim();
        t = t.replaceAll("\\s*(이시죠|시죠|이세요|세요)$", "").trim();
        if (t.length() > 20) t = t.substring(0, 20).trim();
        return t.isEmpty() ? null : t;
    }

    /** 첫인사에서 부르는 말: "병장님이시죠?"(내가 정한 말이 먼저, 없으면 연락처 이름에 맞춰) */
    private String greetFor() {
        if (callAs != null) return callAs + (hasBatchim(callAs) ? "이시죠?" : "시죠?");
        return callerName == null ? null : greetName(callerName);
    }

    /** 연락처에 저장된 이름으로 AI가 부를 말("병장님", "어머님", "김민수 님"). 부르지 않으면 null — 앱 화면이 칸에 보여 준다 */
    static String addressOf(String contactName, String owner) {
        String c = callName(contactName);
        if (c == null) return null;
        String g = new CallBrain(owner == null ? "" : owner, "", contactName, false, 12, 1).greetName(c);
        return g == null ? null : g.replaceAll("(이시죠|시죠)\\?$", "").trim();
    }

    /** 하지 않기로 한 대답을 기록에서 뺀다(내가 고른 말로 바꿨을 때) */
    // ---------- 통화 스크리닝: AI가 넘겨받기 전에 상대가 삼성 비서에게 한 말 ----------
    private static final Pattern REACT = Pattern.compile(
        "^((아니|아니요|아뇨|아닌데|아닌데요|아니야|아니에요|아니라고|아니라니까|싫어|싫어요|뭐|뭐야|뭐예요|뭐에요|뭐라고|뭐라구|뭐라고요|뭔데|뭔데요|뭐지|엥|헐|흠|아|어|음|응|네|예)\\s*)+$");

    /**
     * 삼성 비서의 물음("성함과 용건을 알려주세요")에 한 반응('네' · '아니' · '여보세요?' · '누구세요?' · '왜요?' · '잠깐만요')인가.
     * AI가 물은 것에 한 대답이 아니라서, 넘겨받은 AI는 여기에 따로 대답하지 않고(끝인사로 받지도 않고) 기록에만 남긴다
     */
    boolean isReaction(String raw) {
        String t = clean(raw);
        String bare = t.replaceAll("[\\s,.?!~…]+", " ").trim();
        if (bare.isEmpty()) return true;
        String low = bare.toLowerCase(Locale.ROOT);
        if (YES.matcher(bare).matches() || YES_REPEAT.matcher(bare.replace(" ", "")).matches() || OK_WORD.matcher(bare).matches() || REACT.matcher(bare).matches()) return true;
        if (HELLO.matcher(low).matches() || WAIT.matcher(t).matches() || WHY.matcher(bare).matches() || WHY.matcher(bare + "?").matches()) return true;
        return bare.length() <= 12 && (WHO.matcher(t).find() || AIQ.matcher(low).find() || HUMAN_Q.matcher(t).find());
    }

    /** 대답하지 않을 상대 말을 기록에만 남긴다 */
    void noteHeard(String raw) {
        String t = clean(raw);
        if (!t.isEmpty()) transcript.add(new String[]{"caller", t});
    }

    void dropAi(String say) {
        if (say == null) return;
        for (int i = transcript.size() - 1; i >= 0; i--) {
            String[] x = transcript.get(i);
            if ("ai".equals(x[0]) && x[1].equals(say)) {
                transcript.remove(i);
                return;
            }
        }
    }

    /** 3분 안에 같은 번호가 또 걸었다: 첫마디에 "다시 전화 주셨네요."(광고·사기로 보이면 빼고), 기록에 [다시 건 전화] */
    void setRepeat(boolean r) { repeat = r; }

    boolean isRepeat() { return repeat; }

    /** 첫인사의 부르는 말 뒤에 "다시 전화 주셨네요."를 붙인다 */
    private String withRepeat(String g) {
        if (!repeat || knownWhy != null || spamWhy != null) return g;
        return g == null ? "다시 전화 주셨네요." : g + " 다시 전화 주셨네요.";
    }

    /**
     * 내가 알림에서 '곧 전화한다고 전하기'를 눌렀다: 그 말을 전하고 인사한 뒤 끊는다.
     * "방금 민준 씨가 메시지를 보내셨는데요, 조금 있다가 바로 전화드린대요. 전화 주셔서 감사합니다. 좋은 오후 보내세요."
     */
    Reply ownerSoon() {
        ownerSoon = true;
        callback = true;
        String o = owner.isEmpty() ? "" : owner + (hasBatchim(owner) ? "이 " : "가 ");
        String say = "방금 " + o + "메시지를 보내셨는데요, 조금 있다가 바로 전화드린대요. 전화 주셔서 감사합니다. " + goodbye();
        saidBye = true;
        ended = true;
        waitingMore = false;
        return reply(say, true, "owner");
    }

    /** 내 목소리 되울림 거르기(스피커로 말할 때만). 삼성 통화 스크리닝 화면의 글에는 AI 목소리가 섞이지 않아 끈다 */
    void setEchoCheck(boolean on) { echoCheck = on; }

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
        String g = withRepeat(greetFor());
        if (core == null) intros++;   // 이 첫인사는 "저는 … AI 비서예요"로 소개한다
        return ai(greetText(owner, core, status, g, record, pick("여보세요?", "네, 여보세요?"), ask));
    }

    /**
     * 삼성 통화 스크리닝으로 받았을 때의 첫마디(삼성 비서 안내 뒤에 상대가 말이 없을 때만 한다).
     * 삼성 비서가 이미 인사하고 누구인지·용건을 물었으니 같은 질문을 되풀이하지 않고, "여보세요"도 없이
     * 누구 대신인지와 지금 상황, 그리고 말을 남기라는 말만: "민준 씨가 지금 회의 중이라, AI 비서인 제가 대신 받았어요. 말씀 남겨 주시면 그대로 전해 드릴게요."
     */
    String screenIntro() {
        String ask = pick("말씀 남겨 주시면 그대로 전해 드릴게요.", "용건 말씀해 주시면 그대로 전해 드릴게요.");
        used.add(ask);
        if (knownWhy != null) return ai("AI 비서가 대신 받았어요. " + ask);
        String g = withRepeat(greetFor());
        if (core == null) intros++;
        whys = Math.max(whys, 1);   // 상황을 말했다: 나중에 "왜 못 받아요?"에는 "아까 말씀드린 것처럼"
        return ai(greetText(owner, core, status, g, false, "", ask).trim());
    }

    /**
     * 통화 스크리닝에서 상대가 삼성 비서 안내에 바로 대답해 이 앱의 첫마디(screenIntro)를 할 틈이 없었을 때:
     * 첫 대답 앞에 "저는 민준 씨 대신 받은 AI 비서예요."를 붙여 AI라고 밝힌다(기록도 같게).
     * 대답에 이미 AI라는 말이 있거나, 말없이 끊는 대답(녹음된 광고)이면 그대로 둔다
     */
    Reply disclosed(Reply r) {
        if (r == null || r.say == null || r.say.trim().isEmpty() || r.say.contains("AI")) return r;
        // 광고·사기로 보이면 주인 이름·상황은 말하지 않는다
        boolean spammy = spamWhy != null || knownWhy != null || SPAMMY_REPLY.contains(r.kind) || ("money".equals(r.kind) && callerName == null);
        String pre;
        if (spammy) pre = "저는 AI 비서예요.";
        else {   // 왜 대신 받았는지도 같이: "(아, 어머님이시죠?) 민준 씨가 지금 회의 중이라, AI 비서인 제가 대신 받았어요."
            pre = greetText(owner, core, status, withRepeat(greetFor()), false, "", "").trim();
            if (core == null) intros++;
            whys = Math.max(whys, 1);   // 상황을 말했다: 나중에 "왜 못 받아요?"에는 "아까 말씀드린 것처럼"
        }
        String body = bodyAfter(r, !spammy);
        String say = pre + " " + body;
        for (int i = transcript.size() - 1; i >= 0; i--) {
            String[] x = transcript.get(i);
            if ("ai".equals(x[0]) && x[1].equals(r.say)) {
                x[1] = say;
                break;
            }
        }
        lastAi = say;
        return new Reply(say, r.end, r.kind, null);
    }

    /** 앞에 다른 말(소개 · 앞 대답)이 붙을 때의 대답 본문: "아, 네," 같은 첫머리는 떼고, 인사 · 맞장구만 있는 대답은 용건을 묻는 말로 */
    private String bodyAfter(Reply r, boolean statusSaid) {
        String body = LEAD_ACK.matcher(r.say.trim()).replaceFirst("");   // 앞말 뒤에 "아, …"·"네, …"가 오면 어색해서 뗀다
        String b2 = LEAD_ACK2.matcher(body).replaceFirst("").trim();
        if (b2.length() >= 6) body = b2;
        if (body.isEmpty()) body = r.say.trim();
        if ("iam".equals(r.kind)) body = "전하실 말씀 있으시면 해 주세요.";   // "나 민수": 소개 뒤에 "안녕하세요. 말씀하세요."는 어색하다
        else if ("cont".equals(r.kind)) body = "계속 말씀하세요.";   // "…전화드렸는데요": 소개 뒤에 "듣고 있어요"보다 자연스럽게
        else if (statusSaid && "when".equals(r.kind) && !status.isEmpty()) {   // 앞에서 상황을 말했다: "말씀드린 것처럼 지금 회의 중이라서요."는 겹친다
            String cut = body.replaceFirst("^(말씀드린 것처럼\\s*|아,\\s*)?" + Pattern.quote(status) + "\\s*", "");
            if (!cut.isEmpty()) body = cut;
        }
        return body;
    }

    // 대답 끝의 묻는 말(더 전하실 말씀 · 용건 말씀해 주세요 · 무슨 일로 …): 대답 둘을 하나로 합칠 때 앞 대답에서 뗀다
    private static final Pattern PROMPT_TAIL = Pattern.compile(
        "\\s*((혹시\\s*)?(더|또|다른|그 밖에 또)\\s*[^.?!]*\\?|(전하실|하실) 말씀[^.?!]*[.?]|용건 말씀해 주시면[^.?!]*\\.|말씀 남겨 주시면[^.?!]*\\.|하실 말씀 해 주시면[^.?!]*\\."
            + "|(무슨|어떤) 일로 전화하셨어요\\?|(네,?\\s*)?(편하게\\s*)?말씀하세요\\.|다른 건요\\?)$");

    /** 대답 끝의 묻는 말을 뗀다(둘 다 떼면 빈 글) */
    static String stripPrompt(String say) {
        String s = say == null ? "" : say.trim();
        for (int i = 0; i < 3; i++) {
            String t = PROMPT_TAIL.matcher(s).replaceFirst("").trim();
            if (t.equals(s)) break;
            s = t;
        }
        return s;
    }

    /**
     * 통화 스크리닝: 상대가 또 말해서 못 보낸 앞 대답(물은 것에 한 대답, 묻는 꼬리는 뗀 것)을 이번 대답 앞에 붙여 한 번에 보낸다.
     * 기록에서도 두 줄을 한 줄로
     */
    Reply joinAfter(String carry, Reply r) {
        if (carry == null || carry.trim().isEmpty() || r == null || r.say == null || r.say.trim().isEmpty()) return r;
        String body = bodyAfter(r, carry.contains(status) || carry.contains("AI"));
        if (PROMISE.matcher(carry).find()) {   // 앞 대답에 이미 "전해 드릴게요"가 있다: 뒤 대답의 같은 다짐은 뺀다(인사 · 물음은 남긴다)
            StringBuilder b = new StringBuilder();
            for (String sen : body.split("(?<=[.?!])\\s+")) if (!PROMISE.matcher(sen).find()) b.append(b.length() > 0 ? " " : "").append(sen);
            String nb = LEAD_ACK.matcher(b.toString().trim()).replaceFirst("").trim();
            if (!nb.isEmpty()) body = nb;
        }
        String say = carry.trim() + " " + body;
        for (int i = transcript.size() - 1; i >= 0; i--) {
            String[] x = transcript.get(i);
            if ("ai".equals(x[0]) && x[1].equals(r.say)) {
                x[1] = say;
                break;
            }
        }
        lastAi = say;
        return new Reply(say, r.end, r.kind, null);
    }

    // 전해 주겠다는 다짐 한 문장
    private static final Pattern PROMISE = Pattern.compile("(전해\\s*드릴게요|전해\\s*드려요|전할게요|전해\\s*드리겠|(전화|연락|문자)\\s*드리라고\\s*할게요)");

    /** 앞에서 상황을 말했으면 "말씀드린 것처럼 지금 회의 중이라서요." 같은 상황 문장을 뗀다 */
    String dropStatus(String say) {
        if (say == null || status.isEmpty()) return say;
        String cut = LEAD_ACK.matcher(say.trim()).replaceFirst("").replaceFirst("^(말씀드린 것처럼\\s*|아,\\s*)?" + Pattern.quote(status) + "\\s*", "").trim();
        return cut.isEmpty() ? say : cut;
    }

    private static final Pattern LEAD_ACK = Pattern.compile("^(아,?\\s*네[,.]?|네네[,.]?|네[,.]|아[,.])\\s*");
    // 앞말 뒤에 붙을 때 떼는 맞장구 문장(소개나 앞 대답 바로 뒤의 "그러시군요." · "알겠습니다."는 어색하다)
    private static final Pattern LEAD_ACK2 = Pattern.compile("^((아,?\\s*)?그러시군요|알겠어요|알겠습니다)[.,!]?\\s+");
    private static final Set<String> SPAMMY_REPLY = new HashSet<>(Arrays.asList("sales", "phishing", "robocall", "scam", "spam"));

    /** 상대가 한 말을 듣고 대답을 정한다 */
    Reply heard(String raw) {
        String text = clean(raw);
        if (text.isEmpty() || (echoCheck && isEcho(text))) return silence();
        transcript.add(new String[]{"caller", text});
        silences = 0;
        if (++exchanges > MAX_EXCHANGES) return close(byeYes(), "end");
        if (!HELLO.matcher(text.toLowerCase(Locale.ROOT)).matches()) {   // "여보세요 저 엄마인데요" → "저 엄마인데요"
            String body = HELLO_HEAD.matcher(text).replaceFirst("").trim();
            if (!body.isEmpty()) text = body;
        }
        String bodyCall = stripOwnerCall(text);
        if (bodyCall != null) text = bodyCall;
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
            urgent = wasUrgent;   // "급하게 돈 좀"은 흔한 사기 수법: 급한 전화로 올리지 않고 돈 얘기로 경고만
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
        if (IAM.matcher(text).matches() || namesSelf(text)) {   // 자기소개: 모르는 번호면 누구인지 알 수 있게 기록해 두고 용건을 듣는다
            if (callerName == null) note(text);
            if (iams++ > 0) return reply(fresh("네, 말씀하세요.", "네네, 말씀하세요."), false, "iam");
            String hi = honorIam(kinIn((callerName == null ? "" : callerName + " ") + text));
            return reply(hi != null ? "아, 네 " + hi + ". 말씀하세요." : fresh("아, 네 안녕하세요. 말씀하세요.", "아 네, 안녕하세요. 어떤 일이세요?"), false, "iam");
        }
        if (HELLO.matcher(low).matches()) {   // "여보세요": 첫인사를 못 들은 것 — 짧게 다시, 계속되면 소리가 안 가는 것
            hellos++;
            if (hellos >= 3) return close("잘 안 들리시는 것 같아요. " + byeCore(), "repeat");
            if (hellos == 2) return reply("네, 여보세요. 제 말 잘 들리세요?", false, "hello2");
            String me;
            if (spamWhy != null || knownWhy != null || owner.isEmpty()) me = "전화를 대신 받은 AI 비서예요.";
            else if (whys == 0 && core != null) {
                me = because(owner, core) + ", AI 비서인 제가 대신 받았어요.";
                whys = 1;
            } else me = owner + " 대신 받은 AI 비서예요.";
            return reply("네, 여보세요. " + me + " "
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
            boolean sms = text.contains("문자");   // "문자 좀 달라고": 전화가 아니라 문자
            if (num.find()) return more(numberSaid(num, sms ? "문자 드리라고" : "전화드리라고"), "callback");
            if (urgent) return more(sms ? "네, 바로 문자 드리라고 같이 전할게요." : "네, 바로 전화드리라고 같이 전할게요.", "callback");
            String verb = sms ? "문자 드리라고" : text.contains("연락") ? "연락드리라고" : "전화드리라고";
            if (!callbackOnly(text)) {
                Matcher cm = CALLBACK.matcher(text);
                String before = cm.find() ? dropOwnerTo(text.substring(0, cm.start()).trim()) : "";
                if (before.length() >= 3 && before.length() <= 24 && before.matches(".*[가-힣](다|라|냐|자|래|대)고")
                        && !BAD.matcher(before).find())
                    return more(confirm(before + "요?") + " 네, 그렇게 전하고 " + verb + " 할게요.", "callback");
                return more(fresh("네,", "아 네,") + " 말씀하신 내용이랑 " + (sms ? "문자" : "연락") + " 달라고 하신 거 같이 전해 드릴게요.", "callback");
            }
            return more(fresh("네,", "아 네,") + " " + callbackWhen(text) + " " + verb + " 할게요.", "callback");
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
        boolean purposeDone = plain.matches(".*려[고구]요$") && (timeDetail(plain) != null || ASKS_SOMETHING.matcher(plain).find());
        if (CONTINUES.matcher(plain).find() && !purposeDone && !QUOTE_YO.matcher(plain).find() && !QUESTION.matcher(text).find()) {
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

    // ---------- Gemini와 같이 쓸 때 ----------

    /** 규칙이 지은 대답 대신 Gemini의 말을 했다: 기록의 그 줄을 바꾼다 */
    void swapAi(String oldSay, String newSay) {
        if (newSay == null) return;
        if (oldSay != null && !oldSay.isEmpty()) {
            for (int i = transcript.size() - 1; i >= 0; i--) {
                String[] x = transcript.get(i);
                if ("ai".equals(x[0]) && x[1].equals(oldSay)) {
                    x[1] = newSay;
                    lastAi = newSay;
                    return;
                }
            }
        }
        transcript.add(new String[]{"ai", newSay});
        lastAi = newSay;
    }

    /** Gemini가 본 것을 표시에 합친다(연락처에 있는 사람은 광고로 표시하지 않는다) */
    void mergeAi(boolean u, boolean cb, boolean sp, boolean sc) {
        if (u) urgent = true;
        if (cb) callback = true;
        if (sp && !inContacts && !sales) {
            sales = true;
            if (spamWhy == null) spamWhy = "광고";
        }
        if (sc && !phishing) {
            phishing = true;
            spamWhy = "보이스피싱 의심";
        }
    }

    /** 글자 연습에서 Gemini가 끝낼지 정했다 */
    void setEnded(boolean e) { ended = e; }

    /** Gemini가 광고가 아니라고 봤다(규칙이 잘못 광고로 봤을 때): 광고 표시를 거둔다 */
    void notSales() {
        if (!sales) return;
        sales = false;
        if (!phishing && knownWhy == null) spamWhy = null;
    }

    /** Gemini에게 알려 줄 부르는 말("어머님", "병장님"). 없으면 null */
    String addressForAi() {
        if (callAs != null) return callAs;
        if (callerName == null) return null;
        String g = greetName(callerName);
        return g == null ? null : g.replaceAll("(이시죠|시죠)\\?$", "").trim();
    }

    /** Gemini가 정리한 주인에게 전할 말로 만든 요약(표시는 규칙과 Gemini가 본 것을 합친다) */
    String summaryWith(String memo, boolean u, boolean cb, boolean sp, boolean sc) {
        StringBuilder b = new StringBuilder(tags(u, cb, sp, sc));
        b.append(memo == null || memo.trim().isEmpty() ? "용건은 말하지 않았어요" : memo.trim());
        if (ownerSoon) b.append(" · 곧 전화한다고 전했어요");
        String s = b.toString().trim();
        return s.length() > 240 ? s.substring(0, 239) + "…" : s;
    }

    private String tags(boolean u, boolean cb, boolean sp, boolean sc) {
        StringBuilder b = new StringBuilder();
        if (phishing || sc) b.append("[사기 의심] ");
        if (money) b.append("[돈 얘기] ");
        if (urgent || u) b.append("[급함] ");
        if (repeat && !sales && !sp && !phishing && !sc) b.append("[다시 건 전화] ");
        if (sales || sp) b.append("[광고] ");
        if (callback || cb) b.append("[전화 요청] ");
        if (later) b.append("[다시 건대요] ");
        return b.toString();
    }

    /** 주인에게 보여 줄 한 줄 요약 */
    String summary() {
        StringBuilder b = new StringBuilder(tags(false, false, false, false));
        List<String> said = new ArrayList<>();
        for (String m : messages) if (!"(음성 메시지)".equals(m)) said.add(m);
        if (!said.isEmpty()) b.append(String.join(" / ", said));
        else if (messages.contains("(음성 메시지)")) b.append("음성 메시지를 남겼어요");
        else b.append("용건은 말하지 않았어요");
        if (ownerSoon) b.append(" · 곧 전화한다고 전했어요");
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
        String pIntro = INTRO_CLAUSE.matcher(SELF_SUBJ.matcher(plain).replaceFirst("")).replaceFirst("").trim();   // "저 김민수인데요 …"·"회사 동료인데요 …"는 되짚지 않는다
        if (pIntro.length() >= 4 && !pIntro.equals(plain)) plain = pIntro;
        if (plain.length() > 30) return fresh("네, 메모해 뒀어요.", "네네, 다 적어 뒀어요.", "아, 네, 잘 들었어요.") + " " + relayEnd("그렇게 전해 드릴게요.");
        String[] parts = plain.split("(?<=[.?!])\\s+");   // 여러 문장이면 마지막 문장(부탁은 보통 끝에 온다)만 되짚는다
        String lastPart = parts[parts.length - 1].replaceAll("[.?!]+$", "").trim();
        String lp = FILLER.matcher(lastPart).replaceFirst("").trim();
        if (!lp.isEmpty()) lastPart = lp;
        String quoted = dropOwnerTo(SELF_SUBJ.matcher(lastPart).replaceFirst("").trim()).trim();
        String noIntro = INTRO_CLAUSE.matcher(quoted).replaceFirst("").trim();   // "김민수인데요 다음 주 …" → "다음 주 …"
        if (noIntro.length() >= 4 && !noIntro.equals(quoted)) quoted = dropOwnerTo(SELF_SUBJ.matcher(noIntro).replaceFirst("").trim()).trim();
        if (quoted.isEmpty()) quoted = lastPart.isEmpty() ? plain : lastPart;
        Matcher m = TELL_SO.matcher(quoted);
        if (m.matches()) return confirm(m.group(1) + "요?") + " " + sure();
        m = QUOTE_END.matcher(quoted.replaceAll("요$", ""));
        if (m.matches()) return confirm(m.group(1) + "요?") + " " + sure();
        if (ASK_FOR.matcher(quoted).find()) {
            String base = ASK_FOR.matcher(quoted).replaceFirst("").trim();
            if (!base.isEmpty()) return confirm(base + " 달라고요?") + " " + sure();
        }
        String when = timeEcho(quoted);
        if (when != null && !(quoted.length() <= 20 && hearsay(quoted))) {   // 시간·날짜는 되짚어 확인한다(사람 비서처럼)
            if (q || ASK_INTENT.matcher(quoted).find())
                return confirm(when + "?") + " " + fresh("그건 제가 정해 드릴 수가 없어서요.", "그건 제가 답을 드리기가 어려워서요.")
                    + " " + fresh("여쭤보고 연락드리라고 할게요.", "확인하고 연락드리라고 할게요.");
            return confirm(when + "?") + " " + sure();
        }
        if (q) {
            return fresh("아, 그건 제가 대신 답을 드리기가 어려워서요.", "아, 그건 제가 답해 드릴 수가 없어서요.", "아, 그건 제가 알 수가 없어서요.")
                + " 물어보신 거 " + relayEnd("그렇게 전해 드릴게요.");
        }
        if (quoted.length() <= 20 && hearsay(quoted)) return confirm(quoted.replaceAll("요$", "") + "요?") + " " + sure();
        return fresh(ACK) + " " + fresh("말씀하신 거 ", "") + relayEnd();
    }

    private static final String NUM_KO = "([0-9]{1,2}|한|두|세|네|다섯|여섯|일곱|여덟|아홉|열|열한|열두)";
    private static final String TIME_NEXT = "(?=$|[\\s,.?!~]|반|에|까지|쯤|부터|요|이|가|로|경|정각|전|후|만)";
    // "내일 오후 두 시", "3시 반", "다음 주 월요일", "12월 15일"
    private static final Pattern TIME_DETAIL = Pattern.compile(
        "((오늘|내일|모레|글피|이번\\s*주|다음\\s*주|담주)\\s*)?([월화수목금토일]요일\\s*)?((오전|오후|아침|점심|저녁|밤|새벽)\\s*)?"
        + NUM_KO + "\\s*시(\\s*(반|[0-9]{1,2}\\s*분))?" + TIME_NEXT
        + "|((이번|다음|담)\\s*주\\s*)?[월화수목금토일]요일" + TIME_NEXT
        + "|[0-9]{1,2}\\s*월\\s*[0-9]{1,2}\\s*일" + TIME_NEXT);
    // 주인에게 묻는 말: "괜찮으신지 여쭤보려고요"
    private static final Pattern ASK_INTENT = Pattern.compile("(여쭤|여쭈어|물어)\\s*보(려|고\\s*싶)|괜찮으신지|되시는지|가능하신지|되는지|괜찮은지");

    /** 말 속의 시간·날짜(없으면 null) */
    static String timeDetail(String s) {
        Matcher m = TIME_DETAIL.matcher(s == null ? "" : s);
        return m.find() ? m.group().trim() : null;
    }

    /** 되짚을 시간: "내일 오후 두 시요", "다음 주 월요일이요", "12월 15일까지요" (없으면 null) */
    static String timeEcho(String s) {
        Matcher m = TIME_DETAIL.matcher(s == null ? "" : s);
        if (!m.find()) return null;
        String w = m.group().trim();
        String rest = s.substring(m.end());
        if (rest.startsWith("까지") || rest.startsWith("부터")) return w + rest.substring(0, 2) + "요";
        return w + yo(w);
    }

    /** 받침이 있으면 "이요", 없으면 "요" */
    static String yo(String w) {
        if (w == null || w.isEmpty()) return "요";
        int j = jong(w.charAt(w.length() - 1));
        return j > 0 ? "이요" : "요";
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

    /** "어 민준아 나 민수" → "나 민수": 주인 이름을 부르는 말(…아/야)을 앞에서 뗀다. 뗄 게 없으면 null */
    private String stripOwnerCall(String t) {
        for (String n : ownerNames()) {
            Matcher m = Pattern.compile("^((응|어|네|예|야)[\\s,]*)?" + Pattern.quote(n) + "(아|야)[\\s,.!~]+(?=[가-힣])").matcher(t);
            if (m.find()) {
                String rest = t.substring(m.end()).trim();
                return rest.isEmpty() ? null : rest;
            }
        }
        return null;
    }

    /** "나 민수", "저 김민수요": 연락처 이름을 대며 자기소개만 한 말 */
    private boolean namesSelf(String t) {
        if (bareName(t) && !callsOwner(t)) return true;   // "곽성진.", "김민수입니다"처럼 이름만("민준아"처럼 주인을 부르는 말은 빼고)
        if (callerName == null) return NAME_IAM.matcher(t).matches();
        String c = callerName.replaceAll("\\s*(님|씨)$", "");
        List<String> names = new ArrayList<>();
        if (c.matches("[가-힣]{2,4}")) {
            names.add(c);
            if (c.length() == 3) names.add(c.substring(1));
        }
        for (String n : names)
            if (t.matches("^((응|어|네|예|그래)\\s*)?(나|저)\\s*" + Pattern.quote(n)
                + "\\s*(야|이야|예요|이에요|에요|요|이요|입니다|인데|인데요|임)?[\\s,.!~]*$")) return true;
        return NAME_IAM.matcher(t).matches();
    }

    /**
     * 이름만 말했다("곽성진.", "곽성진이요", "김민수입니다"): 흔한 성 + 두 글자(겹성은 + 두 글자). 통화 스크리닝에서 삼성 비서가
     * "성함과 용건을 알려주세요" 하면 흔히 이렇게 대답한다. 성으로 시작하는 낱말(오늘요 · 정말요 · 이따가 …)은 뺀다.
     * 잘못 알아봐도 "말씀하세요"라고 하는 정도라 크게 어긋나지 않는다
     */
    static boolean bareName(String t) {
        java.util.regex.Matcher m = BARE_NAME.matcher(t == null ? "" : t.trim());
        return m.matches() && !NOT_NAME.matcher(m.group(1)).find();
    }

    private static final String SURNAME1 = "김|이|박|최|정|강|조|윤|장|임|한|오|서|신|권|황|안|송|류|유|전|홍|고|문|양|손|배|백|허|남|심|노|하|곽|성|차|주|우|구|민|진|나|지|엄|채|원|천|방|공|현|함|변|염|여|추|도|소|석|선|설|마|길|연|위|표|명|기|반|왕|금|옥|육|인|맹|제|모|탁|국|어|은|편|용|예|경|봉|사|부|가|복|태|목|형|피|두|감|호|라|빈|승|시|애|간|견|화";
    private static final Pattern BARE_NAME = Pattern.compile("^((?:남궁|황보|제갈|선우|독고|사공|서문)[가-힣]{2}|(?:" + SURNAME1 + ")[가-힣]{2})"
        + "\\s*(이요|이에요|예요|에요|입니다|이고요|인데요|이구요|요)?[\\s,.!~]*$");
    private static final Pattern NOT_NAME = Pattern.compile("^(정말|진짜|이따|이거|이게|이건|이제|이번|이상|이름|이사|이렇|나중|나도|나는|지금|지난|지금|오늘|오전|오후|오래|오랜|내일|모레|모르|모두|고마|고객|고장|감사|수고|안녕|안돼|안해|안되|안 |여보|여기|여러|우리|우선|주말|주문|주소|주세|주차|저녁|아침|점심|배달|배송|배고|택배|전화|전부|전기|문자|문의|문제|문앞|문열|연락|사장|사모|사고|선생|기사|기다|부장|부재|부탁|과장|대리|차장|차량|팀장|실장|원장|원룸|소장|소포|회장|전무|상무|반장|반가|반품|하나|하지|하하|강아|고양|도착|도와|출발|결제|환불|교환|확인|예약|방문|방금|상담|안내|공지|공사|공기|경찰|경비|소방|병원|학교|회사|은행|카드|보험|보상|대출|마트|마지|관리|우편|등기|서류|서울|계약|신청|신고|접수|처리|완료|진행|잠깐|잠시|조금|천천|빨리|급해|급한|중요|별일|아무|그냥|혹시|제발|제가|제꺼|미안|죄송|실례|축하|생일|결혼|모임|회식|약속|시간|장소|번호|성함|용건|일단|먼저|다시|계속|정도|다음|어디|어제|어떻|무슨|누구|언제|얼마|몇시|대박|통화|수리|설치|점검|방역|청소|인터|정수|렌탈|가스|수도|난방|아파|빌라|상가|건물|합의|소송|법원|검찰|국세|세무|구청|시청|주민|우체|구해|가능|맞아|좋아|싫어|괜찮|그래|아니|아냐|성공|기억|정리|설명|소개|연결|동생|형님|누나|언니|오빠|친구|선배|후배|사촌|삼촌|이모|고모|조카|손자|손녀|할머|할아|아버|어머|엄마|아빠|부모|자녀|아들|딸|남편|아내|여친|남친|애인)");

    // 모르는 번호: "나 민수야"(한 낱말 이름 + 야/이야). "저 김민수인데요"는 IAM이 본다
    private static final Pattern NAME_IAM = Pattern.compile("^((응|어|그래)\\s*)?나\\s+(?!(혼자|지금|여기|거기|저기|아직|이제|진짜|정말|괜찮|그래|아냐|아니|바빠|급해|집이|회사|밖이|학교))[가-힣]{2,4}(야|이야)[\\s,.!~]*$");

    // '연락 달라'는 말과 때를 뺀 나머지
    private static final Pattern CALLBACK_FILL = Pattern.compile(
        "(전화|연락|문자)\\s*(좀\\s*)?(보내\\s*)?(해\\s*(줘|달|주|라|라고)|줘|주|달|부탁|바래|바란|하래|하라|드리|해요)[가-힣]*|다시\\s*전화[가-힣]*|콜백[가-힣]*"
        + "|전해\\s*(줘|주|달|드)[가-힣]*|말\\s*(좀\\s*)?해\\s*(줘|주)[가-힣]*"
        + "|(회의|수업|일|미팅|운전|운동|통화|업무|볼일|용무|그거)?\\s*(끝나[가-힣]*|마치[가-힣]*|끝내[가-힣]*)"
        + "|시간\\s*(되|나|날)[가-힣]*|이따가?|나중에|바로|좀|꼭|빨리|최대한|오늘\\s*(안에|중에|중으로)?|저녁에|내일|혹시|그럼|그러면|(?<![가-힣])(네|예|아|어)(?![가-힣])");

    /** "회의 끝나면 바로 연락 좀 달라고 전해 줘요": 연락 달라는 말뿐 */
    private boolean callbackOnly(String text) {
        String t = text;
        for (String n : ownerNames()) t = t.replaceAll(Pattern.quote(n) + "\\s*(씨|님|이)?(한테|에게|께|보고|이|가|는|도)?", " ");
        t = CALLBACK_FILL.matcher(t).replaceAll(" ").replaceAll("[^가-힣]", "");
        return t.length() <= 3;
    }

    private static final Pattern DAY_PART = Pattern.compile("(오늘|내일|모레)(\\s*(아침|점심|저녁|밤|오전|오후))?|(?<![가-힣])(아침|점심|저녁|밤)(?=에)");

    /** 언제 연락하라는지 되짚는다 */
    private static String callbackWhen(String t) {
        Matcher tm = TIME_DETAIL.matcher(t);
        if (tm.find()) {
            String rest = t.substring(tm.end());
            String p = rest.startsWith("까지") ? "까지" : rest.startsWith("전에") ? " 전에" : "에";
            return tm.group().trim() + p;
        }
        Matcher dm = DAY_PART.matcher(t);
        if (dm.find() && !dm.group().trim().equals("오늘")) return dm.group().trim() + (dm.group().trim().matches("내일|모레") ? "" : "에");
        if (t.matches(".*시간\\s*(되|나|날).*")) return "시간 되실 때";
        if (t.matches(".*(이따|나중에).*")) return "이따";
        if (t.matches(".*오늘.*")) return "오늘 안에";
        if (t.matches(".*내일.*")) return "내일";
        return "끝나는 대로 바로";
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
            case "할머니": case "친할머니": return "할머님";
            case "할아버지": case "친할아버지": return "할아버님";
            case "외할머니": return "외할머님";
            case "외할아버지": return "외할아버님";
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
            no = fresh("저희는 괜찮습니다.", "죄송한데 괜찮아요.", "괜찮습니다, 따로 필요한 게 없어서요.");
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

    // ---------- Gemini 키(설정과 따로 둔다: 화면·진행 기록·복사에 섞이지 않게) ----------
    static String gemKey(Context c) {
        String k = prefs(c).getString("gemKey", "");
        return k == null ? "" : k.trim();
    }

    /** 키 저장(빈 글이면 지운다). 키처럼 보이지 않으면 false */
    static boolean setGemKey(Context c, String k) {
        if (k == null || k.trim().isEmpty()) {
            prefs(c).edit().remove("gemKey").remove("gemStatus").apply();
            return true;
        }
        String t = Gem.pickKey(k);   // 새 키(AQ.…)에는 점이 들어 있다. 설명 글이 같이 붙어 와도 키만 고른다
        if (t.isEmpty()) return false;
        prefs(c).edit().putString("gemKey", t).remove("gemStatus").apply();
        return true;
    }

    /** 화면에 보여 줄 키 끝 네 자리 */
    static String gemTail(Context c) {
        String k = gemKey(c);
        return k.length() < 8 ? "" : "…" + k.substring(k.length() - 4);
    }

    static String gemModel(Context c) { return prefs(c).getString("gemModel", ""); }

    static void setGemModel(Context c, String m) {
        if (m != null && !m.isEmpty() && !m.equals(gemModel(c))) prefs(c).edit().putString("gemModel", m).apply();
    }

    /** 마지막으로 Gemini에 물었을 때 어땠나(화면에 보여 준다) */
    static void gemStatus(Context c, Gem.Answer a) {
        if (a == null) return;
        JSONObject o = new JSONObject();
        put(o, "t", System.currentTimeMillis());
        put(o, "ok", a.ok);
        put(o, "model", a.model);
        put(o, "ms", a.ms);
        if (!a.ok) {
            put(o, "why", a.why());
            put(o, "detail", a.detail);
        }
        prefs(c).edit().putString("gemStatus", o.toString()).apply();
    }

    static JSONObject gemState(Context c) {
        JSONObject o = new JSONObject();
        put(o, "has", !gemKey(c).isEmpty());
        put(o, "tail", gemTail(c));
        put(o, "model", gemModel(c));
        try {
            String st = prefs(c).getString("gemStatus", null);
            if (st != null) put(o, "last", new JSONObject(st));
        } catch (Exception e) { /* 무시 */ }
        return o;
    }

    // ---------- 다시 건 전화: 같은 번호가 3분 안에 또 걸면 급한 일일 수 있다 ----------
    static final long REPEAT_MS = 3 * 60 * 1000L;

    /** 울린 전화가 끝났다: 번호와 시각을 적어 둔다(3분 지난 것은 지운다) */
    static void noteRing(Context c, String number) {
        String k = SpamBook.norm(number);
        if (k == null || k.length() < 4) return;
        try {
            JSONObject o = new JSONObject(prefs(c).getString("recentRings", "{}"));
            JSONObject keep = new JSONObject();
            long now = System.currentTimeMillis();
            Iterator<String> it = o.keys();
            while (it.hasNext()) {
                String n = it.next();
                long t = o.optLong(n, 0);
                if (now - t >= 0 && now - t < REPEAT_MS) keep.put(n, t);
            }
            keep.put(k, now);
            prefs(c).edit().putString("recentRings", keep.toString()).apply();
        } catch (Exception e) { /* 기록 없이도 동작 */ }
    }

    /** 이 번호가 3분 안에 걸었다가 끝난 적이 있나 */
    static boolean isRepeat(Context c, String number) {
        String k = SpamBook.norm(number);
        if (k == null || k.length() < 4) return false;
        try {
            long t = new JSONObject(prefs(c).getString("recentRings", "{}")).optLong(k, 0);
            long d = System.currentTimeMillis() - t;
            return t > 0 && d >= 0 && d < REPEAT_MS;
        } catch (Exception e) {
            return false;
        }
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
        put(o, "route", defaultRoute());   // 상대에게 AI 목소리를 들려주는 방법: screen 삼성 통화 스크리닝 · speaker 폰 스피커 · off 받지 않기
        put(o, "engine", "");         // 목소리 엔진(비면 폰 기본 엔진)
        put(o, "joinAuto", true);     // 삼성 '자동 통화 스크리닝'이 스스로 받은 통화에도 AI가 이어서 대답
        put(o, "gem", true);          // Gemini 키가 있으면 Gemini가 대답을 짓는다(없거나 안 되면 대화 규칙)
        put(o, "rules", new JSONArray());   // 사람마다 다르게: [{name, nums[], cid, act: base(받는 방법대로)|off(AI가 받지 않음)|ai(wait초 뒤 AI가 받음), wait, call(부르는 말)}]
        return o;
    }

    /**
     * 갤럭시(안드로이드 16 이상, One UI 8.5부터 통화 스크리닝)는 통화 스크리닝이 기본: 폰 스피커로 튼 AI 목소리는
     * 통화 중 반향 제거가 지워서 상대가 못 듣는다(실제 갤럭시 S25에서 확인). 다른 폰은 폰 스피커가 기본
     */
    static String defaultRoute() {
        String maker = android.os.Build.MANUFACTURER == null ? "" : android.os.Build.MANUFACTURER;
        return "samsung".equalsIgnoreCase(maker) && android.os.Build.VERSION.SDK_INT >= 36 ? "screen" : "speaker";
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
        put(o, "gem", o.optBoolean("gem", true));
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
        String route = o.optString("route", defaultRoute());
        put(o, "route", "screen".equals(route) || "speaker".equals(route) || "off".equals(route) ? route : defaultRoute());
        String eng = o.optString("engine", "");
        put(o, "engine", eng.matches("[A-Za-z0-9_.]{1,100}") ? eng : "");
        put(o, "rules", cleanRules(o.optJSONArray("rules")));
        return o;
    }

    // ---------- 사람마다 다르게 ----------
    static final int MAX_RULES = 60;

    /** 앱 화면에서 온 규칙을 다듬는다: 이름(40자) · 번호(8개까지, 0으로 시작하게 맞춤) · 연락처 id · base|off|ai · 1~40초 · 부르는 말(20자) */
    static JSONArray cleanRules(JSONArray a) {
        JSONArray out = new JSONArray();
        if (a == null) return out;
        for (int i = 0; i < a.length() && out.length() < MAX_RULES; i++) {
            JSONObject r = a.optJSONObject(i);
            if (r == null) continue;
            String name = cut(r.optString("name", "").replaceAll("\\s+", " ").trim(), 40);
            JSONArray nums = new JSONArray();
            JSONArray rn = r.optJSONArray("nums");
            Set<String> seen = new HashSet<>();
            if (rn != null) for (int j = 0; j < rn.length() && nums.length() < 8; j++) {
                String n = SpamBook.norm(rn.optString(j, ""));
                if (n.length() >= 3 && seen.add(n)) nums.put(n);
            }
            if (normName(name).isEmpty() && nums.length() == 0) continue;
            JSONObject c = new JSONObject();
            put(c, "name", name);
            put(c, "nums", nums);
            put(c, "cid", Math.max(-1L, r.optLong("cid", -1L)));
            String act = r.optString("act", "off");
            put(c, "act", "ai".equals(act) || "base".equals(act) ? act : "off");
            put(c, "wait", clamp(r.optInt("wait", 3), 1, 40));
            String call = CallBrain.cleanCallAs(r.optString("call", ""));
            put(c, "call", call == null ? "" : call);
            out.put(c);
        }
        return out;
    }

    /** 이름 비교용: 괄호 안·띄어쓰기·기호·그림 글자를 빼고 소문자로("김민호 병장님 ⭐" → "김민호병장님", "할머니(시골)" → "할머니") */
    static String normName(String s) {
        if (s == null) return "";
        return s.replaceAll("\\(.*?\\)|\\[.*?\\]", "").replaceAll("[^\\p{L}\\p{N}]", "").toLowerCase(java.util.Locale.ROOT);
    }

    /**
     * 이 전화에 맞는 규칙(없으면 null). 연락처 id → 번호 → 이름 순으로 본다.
     * 이름은 연락처에 저장한 이름과 띄어쓰기·기호를 빼고 같을 때만(“할머니” 규칙이 “외할머니”에 걸리지 않게)
     */
    static JSONObject ruleFor(JSONObject set, String number, String name, long cid) {
        JSONArray a = set == null ? null : set.optJSONArray("rules");
        if (a == null || a.length() == 0) return null;
        String key = SpamBook.norm(number);
        String nn = normName(name);
        JSONObject byName = null;
        for (int i = 0; i < a.length(); i++) {
            JSONObject r = a.optJSONObject(i);
            if (r == null) continue;
            if (cid >= 0 && r.optLong("cid", -1L) == cid) return r;
            JSONArray nums = r.optJSONArray("nums");
            if (!key.isEmpty() && nums != null)
                for (int j = 0; j < nums.length(); j++) if (key.equals(SpamBook.norm(nums.optString(j, "")))) return r;
            if (byName == null && !nn.isEmpty() && nn.equals(normName(r.optString("name", "")))) byName = r;
        }
        return byName;
    }

    // ---------- 진행 기록: 전화가 울린 뒤 앱이 무엇을 보고 무엇을 했나(안 될 때 앱 화면에서 바로 보이게) ----------
    static final int KEEP_TRACE = 160;
    private static final java.util.ArrayDeque<String> TRACE = new java.util.ArrayDeque<>();
    private static boolean traceLoaded;
    private static final java.util.regex.Pattern PHONE_LIKE = java.util.regex.Pattern.compile("\\+?\\d[\\d\\- ]{5,}\\d");

    /** 한 줄 남기고 그 줄(시각 붙은 것)을 돌려준다. 전화번호처럼 긴 숫자는 끝 두 자리만 남긴다 */
    static synchronized String trace(Context c, String msg) {
        loadTrace(c);
        java.util.Calendar k = java.util.Calendar.getInstance();
        String m = msg == null ? "" : msg.replaceAll("\\s+", " ").trim();
        java.util.regex.Matcher pm = PHONE_LIKE.matcher(m);
        StringBuffer sb = new StringBuffer();
        while (pm.find()) {
            String d = pm.group().replaceAll("[^0-9]", "");
            pm.appendReplacement(sb, "…" + (d.length() >= 2 ? d.substring(d.length() - 2) : d));
        }
        pm.appendTail(sb);
        m = cut(sb.toString(), 160);
        String line = String.format(java.util.Locale.ROOT, "%02d:%02d:%02d %s", k.get(java.util.Calendar.HOUR_OF_DAY), k.get(java.util.Calendar.MINUTE), k.get(java.util.Calendar.SECOND), m);
        TRACE.addLast(line);
        while (TRACE.size() > KEEP_TRACE) TRACE.pollFirst();
        try { tracePrefs(c).edit().putString("trace", new JSONArray(TRACE).toString()).apply(); } catch (Exception e) { /* 화면에만 */ }
        return line;
    }

    static synchronized JSONArray traceJson(Context c) {
        loadTrace(c);
        return new JSONArray(TRACE);
    }

    static synchronized void clearTrace(Context c) {
        loadTrace(c);
        TRACE.clear();
        tracePrefs(c).edit().remove("trace").apply();
    }

    /** 진행 기록은 따로 둔다(한 줄마다 저장하는데, 통화 기록까지 든 큰 파일을 매번 다시 쓰지 않게) */
    private static SharedPreferences tracePrefs(Context c) {
        return c.getSharedPreferences(PREFS + "_trace", Context.MODE_PRIVATE);
    }

    private static void loadTrace(Context c) {
        if (traceLoaded) return;
        traceLoaded = true;
        try {
            JSONArray a = new JSONArray(tracePrefs(c).getString("trace", "[]"));
            for (int i = Math.max(0, a.length() - KEEP_TRACE); i < a.length(); i++) TRACE.addLast(a.optString(i, ""));
        } catch (Exception e) { /* 처음부터 */ }
    }

    // ---------- 통화 기록(최근 40개) ----------
    static JSONArray log(Context c) {
        try {
            return new JSONArray(prefs(c).getString("log", "[]"));
        } catch (Exception e) {
            return new JSONArray();
        }
    }

    static final int KEEP_LOG = 40, KEEP_AUDIO = 15, KEEP_DETAIL = 10;   // 진행 기록 · 화면 구조 여러 장은 최근 10통만   // 기록은 40통, 상대 목소리 녹음은 최근 15통만(한 통에 최대 4MB쯤)

    static synchronized void addLog(Context c, JSONObject rec) {
        JSONArray old = log(c), out = new JSONArray();
        out.put(rec);
        for (int i = 0; i < old.length(); i++) {
            JSONObject o = old.optJSONObject(i);
            if (o == null) continue;
            if (out.length() >= KEEP_LOG) { deleteFiles(c, o); continue; }
            if (out.length() >= KEEP_DETAIL) {   // 오래된 통화는 진행 기록 · 화면 구조를 덜어 낸다(기록 파일이 너무 커지지 않게)
                o.remove("trace");
                JSONObject d = o.optJSONObject("diag");
                if (d != null) {
                    d.remove("snapUi");
                    d.remove("snapReveal");
                    d.remove("snapTalk1");
                    d.remove("snapTalk2");
                }
            }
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
cat > "$A/app/src/main/java/com/pinpoint/radar/ScreenChat.java" <<'EOF_SCREEN'
package com.pinpoint.radar;

import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashSet;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.regex.Pattern;

/**
 * 삼성 '통화 스크리닝'(텍스트 통화) 화면을 읽고 쓰는 규칙.
 * 일반 앱은 통화 소리에 직접 말을 넣을 수 없고, 폰 스피커로 튼 AI 목소리는 통화 중 반향 제거가 지워 버린다.
 * 삼성 통화 스크리닝은 시스템 기능이라 입력한 글을 삼성 비서 목소리로 통화에 직접 읽어 준다. 그래서 이 앱은
 *   상대 말: 화면에 글로 뜬 말풍선을 읽고 → CallBrain이 대답을 정하고 → 대답: 입력 칸에 넣고 '보내기'를 누른다.
 * 안드로이드 없이 시험할 수 있게 화면 요소는 단순한 Item으로 받는다(앱 쪽 CallAssistService가 접근성 노드에서 만든다).
 *  - 상대 말풍선: 화면 왼쪽에 붙은 글. 마지막 말풍선은 1.4초 동안 그대로여야 다 말한 것으로 본다(말하는 동안 글이 자란다)
 *  - 우리 쪽: 오른쪽 말풍선(삼성 비서 안내 · 이 앱이 입력한 말), 또는 이 앱이 입력한 글과 같은 글
 *  - 가운데 글(시각 · 안내)과 단추 · 통화 화면 글자(받기 · 끊기 · 번호 · 시간)는 읽지 않는다
 * 화면이 위로 밀려 오래된 말풍선이 사라져도 같은 말을 두 번 읽지 않게, 지금 보이는 말풍선 줄을 지금까지 읽은 줄의 끝에 맞춰 본다.
 */
final class ScreenChat {
    static final String SELF = "com.pinpoint.radar";
    static final long STABLE_MS = 1400;     // 마지막 상대 말풍선이 이만큼 그대로면 다 말한 것
    static final long STABLE_END_MS = 800;  // 끝에 마침표 · 물음표가 붙어 있으면(삼성이 한 말을 다 받아 적으면 붙인다) 이만큼만
    static final long LONG_TALK_MS = 9000;  // 계속 자라도 이만큼 지나면 그때까지를 한 번 읽는다(긴 말)
    static final long ASSIST_MS = 10000;    // 처음 이만큼은 왼쪽에 뜬 삼성 비서 안내를 상대 말로 착각하지 않게 본다
    static final int MOVE_TOL = 40;         // 말풍선 위치 흔들림 허용(픽셀)

    /** 화면 요소 하나(접근성 노드를 단순하게 옮긴 것) */
    static final class Item {
        final int idx;   // 앱 쪽에서 실제 노드를 찾는 번호
        final String text, desc, hint, cls, id, pkg;
        final int l, t, r, b;
        final boolean editable, clickable;

        Item(int idx, String text, String desc, String hint, String cls, String id, String pkg,
             int l, int t, int r, int b, boolean editable, boolean clickable) {
            this.idx = idx;
            this.text = text == null ? "" : text;
            this.desc = desc == null ? "" : desc;
            this.hint = hint == null ? "" : hint;
            this.cls = cls == null ? "" : cls;
            this.id = id == null ? "" : id;
            this.pkg = pkg == null ? "" : pkg;
            this.l = l;
            this.t = t;
            this.r = r;
            this.b = b;
            this.editable = editable;
            this.clickable = clickable;
        }

        String label() {
            String x = text.trim();
            return x.isEmpty() ? desc.trim() : x;
        }

        int cx() { return (l + r) / 2; }

        int cy() { return (t + b) / 2; }
    }

    /** 읽은 말풍선: them 상대 · 아니면 우리 쪽 */
    static final class Bubble {
        final boolean them;
        final String raw, norm;
        int y;   // 화면에서 마지막으로 본 위쪽 위치(말풍선은 그대로 있거나 위로만 밀린다)

        Bubble(boolean them, String raw, int y) {
            this.them = them;
            this.raw = raw.trim();
            this.norm = norm(raw);
            this.y = y;
        }

        @Override
        public String toString() { return (them ? "상대:" : "우리:") + raw; }
    }

    private final long t0;
    private final String callerName, callerDigits;
    private final List<Bubble> seen = new ArrayList<>();   // 지금까지 확정한 말풍선(위에서 아래 순서)
    private final List<String> ours = new ArrayList<>();   // 이 앱이 입력해 보낸 글(정규화)
    private String waitNorm = "";
    private long waitSince, talkSince;
    private int misses;               // 화면이 읽은 대화와 이어지지 않은 횟수(계속되면 지금 화면을 새 출발점으로)
    private boolean sidedSeen;        // 왼쪽·오른쪽으로 갈린 말풍선을 본 적이 있나
    private boolean oneColumn;        // 말풍선이 좌우로 갈리지 않고 한 줄로 쌓이는 화면
    private int midSentences;
    int callerSeen;                   // 지금까지 읽은 상대 말 수
    long firstUsAt = -1;              // 우리 쪽(삼성 비서) 말풍선이 처음 보인 때
    int firstUsLen;
    private long lastAssistAt = -1;   // 삼성 비서가 (이 앱이 보낸 글이 아닌) 제 말을 새로 띄운 때 · 그 글자 수
    private int lastAssistLen;
    private final Set<String> assistNorms = new HashSet<>();   // 본 적 있는 삼성 비서 말(글이 늘어나면 새 글로 센다)

    ScreenChat(long now, String callerName, String callerNumber) {
        this.t0 = now;
        this.callerName = norm(callerName == null ? "" : callerName);
        this.callerDigits = callerNumber == null ? "" : callerNumber.replaceAll("[^0-9]", "");
    }

    // ---------- 글 다루기 ----------
    /** 비교용: 한글·영문·숫자만, 영문은 소문자 */
    static String norm(String s) {
        if (s == null) return "";
        StringBuilder b = new StringBuilder(s.length());
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if ((c >= '가' && c <= '힣') || (c >= 'ㄱ' && c <= 'ㅣ') || Character.isDigit(c)) b.append(c);
            else if ((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) b.append(Character.toLowerCase(c));
        }
        return b.toString();
    }

    /** 두 글이 얼마나 비슷한가(글자 두 개씩 묶어 겹치는 정도, 0~1) */
    static double dice(String a, String b) {
        if (a.equals(b)) return 1;
        if (a.length() < 2 || b.length() < 2) return 0;
        List<String> x = new ArrayList<>(), y = new ArrayList<>();
        for (int i = 0; i + 1 < a.length(); i++) x.add(a.substring(i, i + 2));
        for (int i = 0; i + 1 < b.length(); i++) y.add(b.substring(i, i + 2));
        int same = 0;
        List<String> pool = new ArrayList<>(y);
        for (String g : x) if (pool.remove(g)) same++;
        return 2.0 * same / (x.size() + y.size());
    }

    /** raw에서 정규화 글자 n개 뒤의 나머지(이어 말한 부분) */
    static String tail(String raw, int n) {
        int count = 0, i = 0;
        for (; i < raw.length() && count < n; i++) if (!norm(String.valueOf(raw.charAt(i))).isEmpty()) count++;
        return raw.substring(i).replaceFirst("^[\\s,.?!~·…]+", "").trim();
    }

    // ---------- 어떤 화면 요소인가 ----------
    private static final Pattern CALL_PKG = Pattern.compile("incall|dialer|telecom|telephony|callassist|callscreen|screening|bixby|phone|call|assist|intellivoice|galaxyai", Pattern.CASE_INSENSITIVE);
    private static final Pattern NOT_CALL_PKG = Pattern.compile("systemui|launcher|honeyboard|inputmethod|keyboard|gboard", Pattern.CASE_INSENSITIVE);

    /** 전화 앱·통화 화면·통화 스크리닝 쪽 화면인가(이 앱·알림창·키보드는 빼고) */
    static boolean callPkg(String pkg) {
        return pkg != null && !pkg.isEmpty() && !pkg.startsWith(SELF) && CALL_PKG.matcher(pkg).find() && !NOT_CALL_PKG.matcher(pkg).find();
    }

    private static final Set<String> UI_WORDS = new HashSet<>(Arrays.asList(
        "통화중", "통화연결중", "연결중", "발신중", "수신중", "전화수신중", "통화스크리닝", "스크리닝", "스크리닝중", "통화스크리닝중", "텍스트통화", "텍스트통화중",
        "bixby텍스트통화", "빅스비텍스트통화", "받기", "전화받기", "통화받기", "거절", "끊기", "통화종료", "종료", "음성통화로전환", "음성통화", "통화로전환",
        "키패드", "스피커", "음소거", "블루투스", "보내기", "전송", "메시지입력", "메시지를입력하세요", "메시지를입력해주세요", "답장", "빠른답장", "더보기", "답장보내기", "메시지보내기",
        "옵션", "더많은옵션", "통화녹음", "녹음", "녹음중", "번역", "자막", "실시간번역", "통화자막", "휴대전화", "휴대폰", "모바일", "집", "회사",
        "대한민국", "알수없음", "발신자정보없음", "발신번호표시제한", "발신번호없음", "스팸의심", "스팸", "보이스피싱의심", "사기가능성있음", "ai어시스턴트",
        "어시스턴트", "bixby", "빅스비", "나", "상대방", "발신자", "ai", "자동응답", "대기중", "듣는중", "말하는중", "입력중", "응답대기중", "메모",
        "통화추가", "영상통화", "보류", "통화대기", "확인", "취소", "닫기", "설정", "도움말", "callscreening", "screening", "textcall", "answer",
        "decline", "endcall", "send", "typeamessage", "caller", "you", "assistant", "mute", "speaker", "keypad"));
    private static final Pattern TIME = Pattern.compile(
        "^(오전|오후|am|pm)?\\s*\\d{1,2}:\\d{2}(:\\d{2})?\\s*(am|pm)?$|^\\d{1,3}분(\\s*\\d{1,2}초)?$|^\\d{1,2}초$", Pattern.CASE_INSENSITIVE);
    private static final Pattern NUMBERISH = Pattern.compile("^[+()\\d\\s.\\-]{3,}$");

    /** 통화 화면의 글자(단추 이름 · 시간 · 번호 · 건 사람 이름)라 말이 아니다 */
    boolean isChrome(String raw) {
        String t = raw.trim(), n = norm(t);
        if (n.isEmpty() || UI_WORDS.contains(n) || TIME.matcher(t).find() || NUMBERISH.matcher(t).matches()) return true;
        if (!callerName.isEmpty() && n.equals(callerName)) return true;
        return callerDigits.length() >= 7 && n.replaceAll("[^0-9]", "").equals(callerDigits) && n.replaceAll("[0-9]", "").length() <= 6;
    }

    /** 말풍선이 어느 쪽인가: TRUE 왼쪽(상대) · FALSE 오른쪽(우리) · null 가운데·가로 가득(안내) */
    static Boolean side(Item it, int w) {
        if (w <= 0) return null;
        double l = it.l / (double) w, r = it.r / (double) w, c = (l + r) / 2;
        if (r - l >= 0.92) return null;
        if (c < 0.47 && l < 0.35) return Boolean.TRUE;
        if (c > 0.53 && r > 0.65) return Boolean.FALSE;
        return null;
    }

    // 처음 몇 초 동안 왼쪽에 뜬 삼성 비서 안내(누구인지·용건을 묻는 말)를 상대 말로 읽지 않게
    private static final Pattern ASSIST = Pattern.compile(
        "스크리닝|어시스턴트|인공지능|자동\\s*응답|용건|성함|누구신지|무슨\\s*일로\\s*전화|어떤\\s*일로\\s*전화|전화를?\\s*받을\\s*수\\s*없|잠시만\\s*기다려\\s*주|"
            + "연결해\\s*드릴|빅스비|bixby|텍스트\\s*통화|메시지를?\\s*(남기|입력)|screening|assistant", Pattern.CASE_INSENSITIVE);

    // 삼성이 맨 위에 상대의 마지막 말(따옴표 상자)과 함께 붙이는 'AI로 생성된 콘텐츠입니다': 그 위는 머리 부분이라 대화가 아니다
    static final Pattern GEN_NOTE = Pattern.compile("AI\\s*(로|가|를|으로)?\\s*생성(된|한|됨)|AI\\s*생성\\s*(콘텐츠|내용)|generated\\s+by\\s+AI|AI[-\\s]generated", Pattern.CASE_INSENSITIVE);
    // 삼성이 묻는 확인 창의 글("텍스트 통화로 바꿀까요?"): 누가 한 말이 아니다
    private static final Pattern DIALOG_ASK = Pattern.compile("(텍스트\\s*통화|음성\\s*통화|text\\s*call|voice\\s*call)\\s*(로|으로|to)?\\s*(전환|바꾸|바꿀|변경|switch|change).{0,12}(까요|습니까|시겠어요|할래요|\\?)\\s*\\??$", Pattern.CASE_INSENSITIVE);
    private static final Pattern QUOTED = Pattern.compile("^[\"“”'‘’「『].*[\"“”'‘’」』][.!?]?$");

    /** 머리 부분이 끝나는 높이(그 위의 글은 대화가 아니다). 없으면 -1 */
    static int headerCut(List<Item> items, int h) {
        for (Item it : items) {
            if (!callPkg(it.pkg) || h <= 0) continue;
            String tx = it.label();
            if (tx.length() <= 40 && GEN_NOTE.matcher(tx).find() && it.t < h * 0.45) return it.b;
        }
        return -1;
    }

    // 대화 사이에 끼는 삼성 안내(누가 한 말이 아니다): 텍스트 통화로 바뀜 · 스크리닝 시작/끝 · 상대가 끊음
    private static final Pattern SYSTEM_NOTE = Pattern.compile(
        "^(텍스트\\s*통화|통화\\s*스크리닝|스크리닝|음성\\s*통화|통화\\s*녹음)(으로|로|을|를|이|가)?\\s*(전환|시작|종료|연결)\\s*(되었습니다|됐습니다|되었어요|됐어요|했습니다|했어요|합니다|중입니다|중|됨)[.!]?$"
            + "|^상대방?이\\s*(전화|통화)를?\\s*(끊었|종료했)|^통화가\\s*(종료|끝났)|^(text\\s*call|call\\s*screening)\\s*(started|ended)", Pattern.CASE_INSENSITIVE);

    // 말풍선 앞에 말한 사람 이름이 붙어 나오는 화면("상대방: 택배인데요", "AI 어시스턴트: 누구신가요?")
    private static final Pattern THEM_PREFIX = Pattern.compile("^(상대방|상대|발신자|통화\\s*상대|caller)\\s*[:：]\\s*", Pattern.CASE_INSENSITIVE);
    private static final Pattern US_PREFIX = Pattern.compile("^(나|저|AI(\\s*어시스턴트|\\s*비서)?|어시스턴트|비서|bixby|빅스비|you|me|assistant)\\s*[:：]\\s*", Pattern.CASE_INSENSITIVE);

    /** 이 앱이 입력해 보낸 글인가(삼성 화면이 조금 다르게 보여 줘도) */
    boolean isOurs(String raw) {
        String n = norm(raw);
        if (n.isEmpty()) return false;
        for (String o : ours) {
            if (n.equals(o)) return true;
            int a = Math.min(n.length(), o.length()), b = Math.max(n.length(), o.length());
            if (a >= 6 && (o.contains(n) || n.contains(o)) && a >= b * 0.6) return true;
            if (a >= 6 && dice(n, o) >= 0.8) return true;
        }
        return false;
    }

    /** 이 앱이 입력해 보냈다(화면에 다시 보이면 우리 쪽 말로 친다) */
    void sent(String text) {
        String n = norm(text);
        if (!n.isEmpty()) ours.add(n);
    }

    private final Set<String> oursShown = new HashSet<>();   // 화면에 말풍선으로 뜬 이 앱의 말(보낸 글이 정말 나갔는지 보려고)

    /** 이 앱이 보낸 글이 화면에 말풍선으로 떴나 */
    boolean shown(String text) {
        String n = norm(text);
        if (n.isEmpty()) return true;
        for (String o : oursShown) {
            if (o.equals(n)) return true;
            int a = Math.min(n.length(), o.length()), b = Math.max(n.length(), o.length());
            if (a >= 6 && (o.contains(n) || n.contains(o)) && a >= b * 0.6) return true;
            if (a >= 6 && dice(n, o) >= 0.8) return true;
        }
        return false;
    }

    private double indentCol = -1;   // 삼성 비서 말이 시작하는 들여 쓴 자리(화면 너비 비율). 두 줄 이상이 같은 자리에서 시작하면 정한다

    /**
     * 삼성 통화 스크리닝(원 UI 8.5)은 말풍선이 아니라 줄글이다: 상대 말은 왼쪽 끝(7%쯤)에서, 삼성 비서 말은 들여 써서(29%쯤) 시작하고
     * 둘 다 오른쪽 끝까지 이어질 수 있어 가운데 위치로는 가를 수 없다. 이런 화면이면 왼쪽 끝 위치로 가른다(아니면 side)
     */
    private Boolean sideOf(Item it, int w, boolean indentMode) {
        if (indentMode && w > 0) {
            double lf = it.l / (double) w, rf = it.r / (double) w;
            if (rf - lf < 0.92) {
                if (indentCol > 0 && Math.abs(lf - indentCol) < 0.015) return Boolean.FALSE;
                if (lf >= 0.2 && lf <= 0.45 && rf >= 0.8) return Boolean.FALSE;
                if (lf < 0.15) return Boolean.TRUE;
            }
        }
        return side(it, w);
    }

    /** 들여 쓴 줄글 화면인가: 들여 쓴 자리에서 오른쪽 끝까지 가는 줄이 있거나, 두 줄 이상이 같은 들여 쓴 자리에서 시작한다 */
    private boolean indentLayout(List<Item> picked, int w) {
        if (indentCol > 0) return true;
        if (w <= 0) return false;
        boolean wide = false;
        for (Item a : picked) {
            double la = a.l / (double) w, ra = a.r / (double) w;
            if (la < 0.2 || la > 0.45 || ra - la >= 0.92) continue;
            if (ra >= 0.8) wide = true;
            if (ra - la < 0.3) continue;   // 짧은 글(단추 이름 · 가운데 글)은 자리를 정하는 데 쓰지 않는다
            for (Item b : picked) {
                if (b == a) continue;
                double lb = b.l / (double) w, rb = b.r / (double) w;
                if (Math.abs(lb - la) < 0.012 && rb - lb >= 0.3 && rb - lb < 0.92) {   // 두 줄 이상이 같은 들여 쓴 자리에서 시작한다
                    indentCol = la;
                    return true;
                }
            }
        }
        return wide;
    }

    private static final Pattern CONTROL_ID = Pattern.compile("button|btn|handle|container|icon|chip|action|toggle|switch|tab|menu|keypad|dial", Pattern.CASE_INSENSITIVE);
    private static final Pattern MESSAGE_ID = Pattern.compile("message|transcript|bubble|utterance|speech|caption|chat|dialog_text|line_text", Pattern.CASE_INSENSITIVE);

    /** 단추처럼 보이나(누를 수 있는 짧은 글 가운데): 단추 종류 · 단추 같은 id · 맨 아래 단추 줄 */
    static boolean looksLikeControl(Item it, int h) {
        String cls = it.cls.toLowerCase(java.util.Locale.ROOT), id = it.id.substring(it.id.indexOf('/') + 1);
        if (cls.contains("button") || cls.contains("image") || cls.contains("checkbox") || cls.contains("switch")) return true;
        if (MESSAGE_ID.matcher(id).find()) return false;   // 대화 줄(눌러서 펼칠 수 있는 줄도 있다)
        if (CONTROL_ID.matcher(id).find()) return true;
        return h <= 0 || it.t > h * 0.78 || id.isEmpty();
    }

    /** 말로 읽을 글: 보통은 글자(text), 대화 줄인데 글자가 비어 있으면 설명(contentDescription) */
    static String textOf(Item it) {
        String tx = it.text.trim();
        if (!tx.isEmpty()) return tx;
        String id = it.id.substring(it.id.indexOf('/') + 1);
        if (!it.clickable && !it.desc.trim().isEmpty() && MESSAGE_ID.matcher(id).find()) return it.desc.trim();
        return "";
    }

    List<Bubble> lastView = new ArrayList<>();   // 마지막으로 읽은 화면의 말풍선(진행 기록용)

    /** 진행 기록용: 지금 화면에서 누구의 말로 읽었나 */
    String viewText() {
        StringBuilder b = new StringBuilder();
        int n = 0;
        for (Bubble bb : lastView) {
            if (n++ >= 14) break;
            String t = bb.raw.replaceAll("\\s+", " ");
            b.append(bb.them ? "상대: " : isOurs(bb.raw) ? "AI: " : "삼성: ").append(t.length() > 30 ? t.substring(0, 30) + "…" : t).append('\n');
        }
        return b.length() == 0 ? "(읽은 말 없음)" : b.toString().trim();
    }

    /** 지금 화면의 말풍선(위에서 아래로). 단추 · 통화 화면 글자 · 가운데 안내는 뺀다 */
    List<Bubble> bubbles(List<Item> items, int w, int h, long now) {
        Item input = findInput(items);
        int cut = headerCut(items, h);
        List<Item> picked = new ArrayList<>();
        for (Item it : items) {
            if (!callPkg(it.pkg) || it.editable) continue;
            String tx = textOf(it);
            if (tx.isEmpty() || tx.length() > 600 || isChrome(tx) || GEN_NOTE.matcher(tx).find() || DIALOG_ASK.matcher(tx).find()) continue;
            if (it.r - it.l <= 2 || it.b - it.t <= 2) continue;
            if (cut > 0 && it.t < cut) continue;                                // 머리 부분(상대의 마지막 말을 다시 보여 주는 상자 · 상태)
            if (h > 0 && it.t < h * 0.35 && QUOTED.matcher(tx).matches()) continue;   // 따옴표로 다시 보여 주는 상대 말
            if (input != null) {
                if (it.t >= input.t - 4) continue;                              // 입력 칸 줄과 그 아래(단추)
                if (it.clickable && it.b > input.t - h * 0.16) continue;        // 입력 칸 바로 위 빠른 답장 단추
            } else if (it.clickable && tx.length() <= 14 && looksLikeControl(it, h)) {
                continue;                                                       // 단추(대화 줄은 눌러서 펼칠 수 있어도 읽는다)
            }
            picked.add(it);
        }
        Collections.sort(picked, (a, b) -> a.t != b.t ? Integer.compare(a.t, b.t) : Integer.compare(a.l, b.l));
        boolean indent = indentLayout(picked, w);
        for (Item it : picked) {   // 먼저 화면 모양을 본다: 좌우로 갈린 말풍선이 있나, 가운데 문장만 쌓이나
            String raw = textOf(it);
            if (sideOf(it, w, indent) != null) sidedSeen = true;
            else if (!sidedSeen && norm(raw).length() >= 4 && raw.matches(".*[가-힣].*")) midSentences++;
        }
        if (!sidedSeen && midSentences >= 2) oneColumn = true;   // 좌우로 갈리지 않는 화면: 가운데 글도 말로 본다
        List<Bubble> out = new ArrayList<>();
        for (Item it : picked) {
            String raw = textOf(it);
            Boolean s = sideOf(it, w, indent), named = null;
            java.util.regex.Matcher pm = THEM_PREFIX.matcher(raw);
            if (pm.find()) {
                named = Boolean.TRUE;
                raw = raw.substring(pm.end()).trim();
            } else if ((pm = US_PREFIX.matcher(raw)).find()) {
                named = Boolean.FALSE;
                raw = raw.substring(pm.end()).trim();
            }
            if (raw.isEmpty() || SYSTEM_NOTE.matcher(raw).find()) continue;   // '텍스트 통화로 전환되었어요' 같은 안내는 누구의 말도 아니다
            if (named != null && !isOurs(raw)) s = named;   // 이름표가 있으면 그대로 믿는다
            else if (isOurs(raw)) s = Boolean.FALSE;
            else if (s == null) {
                // 한 줄 화면: 맨 위 머리(이름·번호·상태)는 빼고 읽는다("네" 한 글자 대답도 읽되 숫자 한 개는 뺀다). 삼성 비서 안내는 언제든 우리 쪽으로
                if (!oneColumn || sidedSeen || it.t < h * 0.12 || norm(raw).isEmpty() || norm(raw).matches("[0-9]")) continue;
                s = !ASSIST.matcher(raw).find();
            } else if (s && callerSeen == 0 && now - t0 < ASSIST_MS && ASSIST.matcher(raw).find()) {
                s = Boolean.FALSE;                                             // 처음 몇 초 왼쪽에 뜬 삼성 비서 안내
            }
            if (!s && firstUsAt < 0 && !isOurs(raw)) {
                firstUsAt = now;
                firstUsLen = raw.length();
            }
            out.add(new Bubble(s, raw, it.t));
        }
        for (Bubble bb : out) if (!bb.them && oursShown.size() < 200 && isOurs(bb.raw)) oursShown.add(bb.norm);
        // 삼성 비서의 말이 읽는 만큼 글이 늘어나며 뜨면, 늘어날 때마다 '다 읽을 때'를 뒤로 미룬다(맨 아래 삼성 비서 말풍선만 본다)
        for (int i = out.size() - 1; i >= 0; i--) {
            Bubble bb = out.get(i);
            if (bb.them) continue;
            if (isOurs(bb.raw)) break;   // 맨 아래 우리 쪽 말이 이 앱이 보낸 글이면 삼성 비서는 그 뒤에 말하지 않았다
            if (assistNorms.size() > 200) assistNorms.clear();
            if (assistNorms.add(bb.norm)) {
                lastAssistAt = now;
                lastAssistLen = bb.raw.length();
            }
            break;
        }
        return out;
    }

    /** 마지막 update에서 새로 확정한 줄 {누구, 말}: "상대" · "삼성 비서"(이 앱이 보낸 글은 빼고). Gemini에게 통화 내용을 보여 주려고 */
    final List<String[]> lastLines = new ArrayList<>();

    /** 한 번 읽기: 새로 다 말한 상대 말을 차례로 돌려준다 */
    List<String> update(List<Item> items, int w, int h, long now) {
        List<String> out = new ArrayList<>();
        lastLines.clear();
        List<Bubble> v = bubbles(items, w, h, now);
        lastView = v;
        if (v.isEmpty()) return out;
        int start = align(v);
        if (start < 0) return out;
        if (start > 0 && !seen.isEmpty()) {   // 마지막으로 읽은 상대 말풍선이 자랐다(같은 말풍선에 이어 말했다)
            Bubble cur = v.get(start - 1), last = seen.get(seen.size() - 1);
            if (cur.them && last.them && cur.norm.length() > last.norm.length() + 1 && cur.norm.startsWith(last.norm)) {
                if (start < v.size() || steady(cur.norm, cur.raw, now)) {
                    String add = tail(cur.raw, last.norm.length());
                    seen.set(seen.size() - 1, cur);
                    waitNorm = "";
                    if (!norm(add).isEmpty()) {
                        out.add(add);
                        lastLines.add(new String[]{"상대", add});
                        callerSeen++;
                    }
                }
                if (start == v.size()) return out;
            }
        }
        for (int i = start; i < v.size(); i++) {
            Bubble bb = v.get(i);
            // 뒤에 우리 말풍선만 있으면(상대가 말을 시작한 사이 우리 말이 아래에 붙었다) 아직 자라는 중일 수 있다: 마지막 말풍선처럼 기다린다
            boolean onlyUsAfter = true;
            for (int k = i + 1; k < v.size() && onlyUsAfter; k++) if (v.get(k).them) onlyUsAfter = false;
            if (bb.them && onlyUsAfter && !steady(bb.norm, bb.raw, now)) break;   // 아직 말하는 중일 수 있다
            seen.add(bb);
            waitNorm = "";   // 확정할 때마다 기다리던 글을 비운다(다음 말이 앞말과 비슷하게 시작해도 새 말로 센다)
            if (bb.them) {
                out.add(bb.raw);
                lastLines.add(new String[]{"상대", bb.raw});
                callerSeen++;
            } else if (!isOurs(bb.raw)) {   // 삼성 비서가 제 말(안내 · 되묻기)을 했다: 다 읽을 때까지 이 앱은 보내지 않는다
                lastAssistAt = now;
                lastAssistLen = bb.raw.length();
                lastLines.add(new String[]{"삼성 비서", bb.raw});
            }
        }
        return out;
    }

    /**
     * 같은 글이 STABLE_MS 동안 그대로였나(계속 바뀌어도 LONG_TALK_MS가 지나면 그때까지를 읽는다).
     * 끝에 마침표 · 물음표 · 느낌표가 붙었으면 다 받아 적은 것이라 STABLE_END_MS만 기다린다(대답이 0.6초 빨라진다)
     */
    private boolean steady(String n, String raw, long now) {
        if (!n.equals(waitNorm)) {
            boolean sameTalk = !waitNorm.isEmpty() && (n.startsWith(waitNorm) || waitNorm.startsWith(n) || dice(n, waitNorm) >= 0.6);
            if (!sameTalk) talkSince = now;
            waitNorm = n;
            waitSince = now;
            return now - talkSince >= LONG_TALK_MS;
        }
        boolean done = raw != null && raw.trim().matches(".*[가-힣a-zA-Z0-9][.?!。]+[\"'”’)]*$");
        return now - waitSince >= (done ? STABLE_END_MS : STABLE_MS) || now - talkSince >= LONG_TALK_MS;
    }

    /**
     * 지금 보이는 줄에서 아직 안 읽은 첫 자리. 이어지지 않으면 -1(몇 번 계속되면 지금 화면을 새 출발점으로).
     * 마지막으로 읽은 말풍선과 맞는 자리 i마다 거꾸로 짝을 맞춰 본다: 우리 쪽 말풍선은 한쪽에만 있어도 건너뛰지만(분류가 바뀌거나 늦게 뜬다)
     * 상대 말풍선이 어긋나면 그 자리는 틀린 것이다. 읽은 줄이 다 맞았는데 화면에 그보다 앞선 상대 말이 남으면 틀린 자리다
     * (통화 처음부터 읽었으니 처음 읽은 말보다 앞선 상대 말은 있을 수 없다). 맞은 짝이 가장 많은 자리를 고른다(같으면 아래쪽).
     */
    private int align(List<Bubble> v) {
        if (seen.isEmpty()) return 0;
        int base = Math.max(0, seen.size() - 12);   // 최근 12개까지만 맞춰 본다
        for (int pass = 0; pass < 2; pass++) {   // 0: 같거나 이어 말한 것 · 1: 조금 고쳐 적힌 것까지
            boolean fuzzy = pass == 1;
            int bestI = -1, bestScore = 0;
            for (int i = v.size() - 1; i >= 0; i--) {
                // v[i]를 '이미 읽은 마지막 자리'로 보고 거꾸로 짝을 맞춘다. 읽은 줄 끝의 우리 말풍선은 화면에서 빠져 있어도 된다.
                // 짝이 된 말풍선은 지난번 본 자리보다 아래로 내려갈 수 없다(대화는 아래에 붙고 위로만 밀린다):
                // 같은 말이 되풀이될 때 한 바퀴 어긋나게 맞추면 말풍선이 아래로 내려간 꼴이 되어 걸러진다
                int score = 0, j = i, k = seen.size() - 1;
                boolean ok = true;
                while (j >= 0 && k >= base) {
                    Bubble a = v.get(j), b = seen.get(k);
                    if (match(a, b, true, fuzzy)) {
                        if (a.y - b.y > MOVE_TOL) { ok = false; break; }
                        score++;
                        j--;
                        k--;
                    }
                    else if (j == i && !b.them) k--;      // v[i]는 짝이 있어야 한다: 읽은 줄 쪽의 우리 말만 건너뛴다
                    else if (j == i) { ok = false; break; }
                    else if (!a.them) j--;
                    else if (!b.them) k--;
                    else { ok = false; break; }
                }
                if (ok && score == 0) ok = false;
                if (ok && k < base && base == 0) {   // 읽은 줄을 다 맞췄는데 화면에 더 앞선 상대 말이 있으면 틀린 자리
                    for (int x = 0; x <= j; x++) if (v.get(x).them) { ok = false; break; }
                }
                if (ok && score > bestScore) {
                    bestScore = score;
                    bestI = i;
                }
            }
            if (bestI >= 0) {
                misses = 0;
                remember(v, bestI, fuzzy);
                return bestI + 1;
            }
        }
        if (++misses >= 5) {   // 2초 넘게 이어지지 않는다: 화면이 새로 그려졌다고 보고 지금 화면을 다 읽은 것으로
            misses = 0;
            seen.clear();
            seen.addAll(v);
            waitNorm = "";
        }
        return -1;
    }

    /** 고른 자리대로 짝을 다시 맞춰, 읽은 말풍선들의 위치를 지금 위치로 고쳐 둔다 */
    private void remember(List<Bubble> v, int i, boolean fuzzy) {
        int j = i, k = seen.size() - 1, base = Math.max(0, seen.size() - 12);
        while (j >= 0 && k >= base) {
            Bubble a = v.get(j), b = seen.get(k);
            if (match(a, b, true, fuzzy)) { b.y = a.y; j--; k--; }
            else if (j == i && !b.them) k--;
            else if (!a.them) j--;
            else if (!b.them) k--;
            else break;
        }
    }

    private static boolean match(Bubble a, Bubble b, boolean grow, boolean fuzzy) {
        if (a.them != b.them) return false;
        if (a.norm.equals(b.norm)) return true;
        if (grow && b.norm.length() >= 2 && a.norm.startsWith(b.norm)) return true;
        return fuzzy && a.norm.length() >= 6 && b.norm.length() >= 6 && dice(a.norm, b.norm) >= 0.75;
    }

    // ---------- 찾을 것: 입력 칸 · 보내기 · 입력 칸 열기 · 통화 스크리닝 시작 ----------
    private static final Pattern INPUT_HINT = Pattern.compile("메시지|입력|답장|텍스트|글자|작성|쓰기|message|msg|chat|type|reply|text|input|edit|compose", Pattern.CASE_INSENSITIVE);

    /** 글을 넣을 칸(전화 쪽 화면의 가장 아래 입력 칸, 메시지 입력 칸이면 먼저) */
    static Item findInput(List<Item> items) {
        Item best = null;
        long bestScore = Long.MIN_VALUE;
        for (Item it : items) {
            if (!it.editable || !callPkg(it.pkg)) continue;
            long score = it.b;
            if (INPUT_HINT.matcher(it.hint + " " + it.desc + " " + it.id).find()) score += 100000;
            if (score > bestScore) {
                bestScore = score;
                best = it;
            }
        }
        return best;
    }

    /** 입력 칸이 메시지를 쓰는 칸처럼 보이나(통화 키패드 숫자 칸과 구별) */
    static boolean messageInput(Item input) {
        return input != null && INPUT_HINT.matcher(input.hint + " " + input.desc + " " + input.id).find();
    }

    private static final Pattern SEND = Pattern.compile(
        "^(보내기|전송|전송하기|보냄|말하기|읽어\\s*주기|메시지\\s*보내기|send|send message)([,\\s]*(버튼|button))?$", Pattern.CASE_INSENSITIVE);
    private static final Pattern NOT_SEND = Pattern.compile("음성|마이크|녹음|이모|첨부|더\\s*보기|옵션|듣기|스피커|소리|mic|voice|emoji|attach|more|option|listen|speaker|sound", Pattern.CASE_INSENSITIVE);

    /** 보내기 단추: '보내기·전송' 이름이 있으면 입력 칸에 가장 가까운 것, 없으면 입력 칸 오른쪽의 이름 없는 아이콘 */
    static Item findSend(List<Item> items, Item input) {
        if (input == null) return null;
        Item best = null;
        long bestD = Long.MAX_VALUE;
        for (Item it : items) {
            if (it == input || it.editable || !callPkg(it.pkg)) continue;
            boolean named = SEND.matcher(it.text.trim()).matches() || SEND.matcher(it.desc.trim()).matches()
                || it.id.toLowerCase(Locale.ROOT).matches(".*[/_:](send|btn_send|send_button|submit)\\b.*");
            if (!named) continue;
            long d = Math.abs(it.cy() - input.cy()) * 4L + Math.abs(it.cx() - input.r);
            if (d < bestD) {
                bestD = d;
                best = it;
            }
        }
        if (best != null) return best;
        int hgt = Math.max(1, input.b - input.t);
        for (Item it : items) {
            if (it == input || it.editable || !it.clickable || !callPkg(it.pkg) || !it.text.trim().isEmpty()) continue;
            if (!it.desc.trim().isEmpty() && (NOT_SEND.matcher(it.desc).find() || !SEND.matcher(it.desc.trim()).matches())) continue;
            if (it.l < input.r - 30 || it.cy() < input.t - hgt || it.cy() > input.b + hgt) continue;
            long d = Math.abs(it.l - input.r) + Math.abs(it.cy() - input.cy());
            if (d < bestD) {
                bestD = d;
                best = it;
            }
        }
        return best;
    }

    private static final Pattern REVEAL = Pattern.compile(
        "텍스트\\s*통화|텍스트로\\s*(답장|대화|통화|말하기)|메시지\\s*(입력|작성|쓰기)|직접\\s*입력|키보드|입력하기|답장하기|글로\\s*답|"
            + "type\\s*a?\\s*message|text\\s*call|reply\\s*with\\s*text|type\\s*(a\\s*)?reply", Pattern.CASE_INSENSITIVE);
    // 듣기·스피커: 누르면 상대 목소리가 폰에서 갑자기 나온다(회의 중에 거슬린다) — 사람이 직접 누를 때만
    private static final Pattern DANGER = Pattern.compile("받기|음성\\s*통화|통화로\\s*전환|끊기|거절|종료|듣기|들어\\s*보기|스피커|소리\\s*켜|음소거|answer|accept|decline|end|hang|listen|speaker|unmute", Pattern.CASE_INSENSITIVE);

    /** 입력 칸이 안 보일 때 여는 단추(텍스트 통화 · 메시지 입력). 받기 · 끊기 · 음성 통화로 바꾸기는 절대 고르지 않는다 */
    // 갤럭시(원 UI 8.5) 스크리닝 화면 아래: '텍스트 통화' 단추와 '답장 보내기' 손잡이. 텍스트 통화가 먼저(내가 글로 대답하는 방식으로 바뀐다)
    private static final Pattern REVEAL_2 = Pattern.compile("답장\\s*(보내기|쓰기|입력)|send\\s*a?\\s*reply", Pattern.CASE_INSENSITIVE);

    static Item findReveal(List<Item> items) {
        Item r = findReveal(items, REVEAL);
        return r != null ? r : findReveal(items, REVEAL_2);
    }

    private static Item findReveal(List<Item> items, Pattern p) {
        Item fallback = null;
        for (Item it : items) {
            if (!callPkg(it.pkg) || it.editable || it.id.toLowerCase(java.util.Locale.ROOT).contains("reject")) continue;   // 울리는 화면의 '메시지 보내기'는 거절이다
            String lb = it.label();
            if (lb.isEmpty() || lb.length() > 30 || !p.matcher(lb).find() || DANGER.matcher(lb).find()) continue;
            if (it.clickable) return it;
            if (fallback == null) fallback = it;
        }
        return fallback;
    }

    private static final Pattern SCREEN_BTN = Pattern.compile(
        "^(ai\\s*)?(통화\\s*)?스크리닝(\\s*(시작|하기))?$|^(bixby\\s*|빅스비\\s*)?텍스트\\s*통화$|^텍스트로\\s*(전화\\s*)?받기$|"
            + "^(screen\\s*call|call\\s*screening|screen|text\\s*call|bixby\\s*text\\s*call)$", Pattern.CASE_INSENSITIVE);

    // 원 UI 8.5(한국어) 갤럭시: 울리는 화면의 단추가 '통화 어시스트'(id ai_call_floating_button_container)다.
    // 누르면 바로 스크리닝이 시작되거나, 고르는 창(통화 스크리닝 · 텍스트 통화 …)이 뜬다 → findScreenChoice
    private static final Pattern ASSIST_BTN = Pattern.compile("^(ai\\s*)?통화\\s*어시스트$|^call\\s*assist$", Pattern.CASE_INSENSITIVE);
    private static final Pattern SCREEN_ID = Pattern.compile("ai_call_floating_button|ai_call_assist|call_screening|screen_call|text_call", Pattern.CASE_INSENSITIVE);

    /** 울리는 전화 화면의 '통화 스크리닝'('텍스트 통화') 단추. 없으면 '통화 어시스트' 단추 */
    static Item findScreenButton(List<Item> items) {
        Item direct = findLabeled(items, SCREEN_BTN);
        if (direct != null) return direct;
        Item assist = findLabeled(items, ASSIST_BTN);
        if (assist != null) return assist;
        for (Item it : items) {   // 이름을 못 읽으면 화면 요소 id로(누를 수 있는 것만, 받기·거절 같은 이름이면 안 누름)
            if (!callPkg(it.pkg) || it.editable || !it.clickable || it.id.isEmpty()) continue;
            String lb = it.label();
            if (SCREEN_ID.matcher(it.id).find() && (lb.isEmpty() || !DANGER.matcher(lb).find())) return it;
        }
        return null;
    }

    // 폰을 쓰는 중에 온 전화는 화면 위쪽 작은 팝업으로 뜬다(통화 어시스트 단추가 없다). 팝업의 이름·번호 줄을 누르면 전체 화면으로 열린다.
    // 받기·거절·메시지 단추(와 이름 없는 작은 단추) 위는 절대 누르지 않는다
    private static final Pattern POPUP_NO = Pattern.compile("받기|수락|거절|메시지|문자|답장|끊기|종료|answer|accept|decline|reject|message|reply|end|sms", Pattern.CASE_INSENSITIVE);

    /** 작은 팝업으로 울릴 때 눌러서 전체 화면으로 열 줄(이름·번호). 팝업이 아니거나 안전하게 누를 곳이 없으면 null */
    static Item popupTapTarget(List<Item> items, int w, int h) {
        if (findScreenButton(items) != null) return null;
        int n = 0, bottom = 0;
        List<Item> danger = new ArrayList<>();
        for (Item it : items) {
            if (!callPkg(it.pkg)) continue;
            n++;
            bottom = Math.max(bottom, it.b);
            String lb = it.label(), id = it.id.toLowerCase(java.util.Locale.ROOT);
            boolean small = it.r - it.l < w * 0.45;
            if (it.clickable && (POPUP_NO.matcher(lb).find() || POPUP_NO.matcher(id).find() || (lb.trim().isEmpty() && small))) danger.add(it);
        }
        if (n == 0 || bottom > h * 0.45 || danger.isEmpty()) return null;   // 전화 화면이 아래까지 있거나(팝업 아님) 받기·거절 단추가 안 보인다
        Item best = null;
        for (Item it : items) {
            if (!callPkg(it.pkg) || it.editable) continue;
            String lb = it.text.trim();
            if (lb.isEmpty() || lb.length() > 40 || POPUP_NO.matcher(lb).find() || POPUP_NO.matcher(it.id).find()) continue;
            if (it.cls.contains("Button") || it.cls.contains("Image") || it.b - it.t > h * 0.12 || it.r - it.l < 8) continue;
            int cx = (it.l + it.r) / 2, cy = (it.t + it.b) / 2;
            boolean hit = false;
            for (Item d : danger) {
                if (cx >= d.l - 12 && cx <= d.r + 12 && cy >= d.t - 12 && cy <= d.b + 12) { hit = true; break; }
            }
            if (!hit && (best == null || it.t < best.t)) best = it;
        }
        return best;
    }

    /** '통화 어시스트'처럼 누르면 고르는 창이 뜰 수 있는 단추인가 */
    static boolean isAssist(Item it) {
        if (it == null) return false;
        String lb = it.label().trim().replaceFirst("[,\\s]*(버튼|button)$", "").trim();
        return !SCREEN_BTN.matcher(lb).matches();
    }

    private static Item findLabeled(List<Item> items, Pattern p) {
        Item fallback = null;
        for (Item it : items) {
            if (!callPkg(it.pkg) || it.editable) continue;
            for (String lb0 : new String[]{it.text, it.desc}) {
                String lb = lb0.trim().replaceFirst("[,\\s]*(버튼|button)$", "").trim();
                if (lb.isEmpty() || lb.length() > 24 || !p.matcher(lb).matches()) continue;
                if (it.clickable) return it;
                if (fallback == null) fallback = it;
            }
        }
        return fallback;
    }

    // '통화 어시스트'를 누른 뒤 뜨는 고르는 창에서 고를 것: 통화 스크리닝 · 텍스트 통화. 통역·번역·끊기·듣기는 절대 안 고른다
    private static final Pattern CHOICE = Pattern.compile("스크리닝|텍스트\\s*통화|텍스트로\\s*(전화\\s*)?받기|call\\s*screening|screen\\s*call|text\\s*call", Pattern.CASE_INSENSITIVE);
    private static final Pattern CHOICE_NO = Pattern.compile("통역|번역|translat|거절|끊기|종료|decline|end\\s*call|hang|듣기|listen|스피커|speaker|설정|setting|더\\s*알아|learn", Pattern.CASE_INSENSITIVE);

    /** 고르는 창의 '통화 스크리닝'(또는 '텍스트 통화') 항목 */
    static Item findScreenChoice(List<Item> items) {
        Item text = null, other = null, textLoose = null, otherLoose = null;
        for (Item it : items) {
            if (!callPkg(it.pkg) || it.editable) continue;
            String lb = it.label().trim();
            if (lb.isEmpty() || lb.length() > 40 || !CHOICE.matcher(lb).find() || CHOICE_NO.matcher(lb).find()) continue;
            boolean isText = CHOICE_TEXT.matcher(lb).find();
            if (it.clickable) {
                if (isText && text == null) text = it;
                else if (!isText && other == null) other = it;
            } else if (isText && textLoose == null) textLoose = it;
            else if (!isText && otherLoose == null) otherLoose = it;
        }
        // 텍스트 통화가 먼저: 삼성 비서가 이름·용건을 되묻는 단계 없이 AI가 바로 글로 대답한다
        return text != null ? text : other != null ? other : textLoose != null ? textLoose : otherLoose;
    }

    private static final Pattern CHOICE_TEXT = Pattern.compile("텍스트|text", Pattern.CASE_INSENSITIVE);

    // '텍스트 통화'를 누른 뒤 뜰 수 있는 확인 창의 단추(처음 쓸 때 안내 · 바꿀까요?). 동의 · 허용 같은 약관 · 권한 창은 누르지 않는다
    private static final Pattern CONFIRM = Pattern.compile(
        "^(확인|시작|시작하기|전환|전환하기|계속|계속하기|텍스트\\s*통화\\s*(시작|하기)|텍스트\\s*통화로\\s*(전환|바꾸기)|ok|start|continue|switch)$", Pattern.CASE_INSENSITIVE);

    static Item findConfirm(List<Item> items) {
        for (Item it : items) {
            if (!callPkg(it.pkg) || it.editable || !it.clickable) continue;
            String lb = it.label().trim().replaceFirst("[,\\s]*(버튼|button)$", "");
            if (!lb.isEmpty() && lb.length() <= 20 && CONFIRM.matcher(lb).find() && !DANGER.matcher(lb).find()) return it;
        }
        return null;
    }

    private static final Pattern MARK = Pattern.compile("스크리닝|텍스트\\s*통화|어시스턴트|call\\s*screening|screening|text\\s*call|assistant", Pattern.CASE_INSENSITIVE);

    /** 통화 스크리닝(텍스트 통화) 화면이 보이나: 메시지 입력 칸, 또는 스크리닝 표시와 말풍선 */
    boolean screeningUi(List<Item> items, int w) {
        if (messageInput(findInput(items))) return true;
        boolean mark = false, bubble = false;
        for (Item it : items) {
            if (!callPkg(it.pkg)) continue;
            if (!mark && MARK.matcher(it.label() + " " + it.hint).find()) mark = true;
            if (!bubble && !it.editable && !it.text.trim().isEmpty() && !isChrome(it.text) && side(it, w) != null && it.text.trim().length() >= 2) bubble = true;
        }
        return mark && (bubble || findInput(items) != null);
    }

    private static final Pattern STRONG = Pattern.compile("스크리닝|screening", Pattern.CASE_INSENSITIVE);

    /**
     * 삼성이 스스로(자동 통화 스크리닝) 받은 통화에 끼어들어도 되나: 보통 통화를 내가 받았을 때 끼지 않게 엄격히 본다.
     * 메시지 입력 칸이 있거나, 누를 수 없는 '스크리닝' 표시 글과 좌우로 갈린 말풍선이 함께 있어야 한다
     * (울리는 화면의 '통화 스크리닝' 단추 글자는 말풍선이 없어서 걸리지 않는다)
     */
    private static final Pattern STRONG_PHRASE = Pattern.compile("스크리닝\\s*중|screening\\s*(in\\s*progress|now)|is\\s*screening", Pattern.CASE_INSENSITIVE);
    private static final Pattern TEXT_CALL_BTN = Pattern.compile("^텍스트\\s*통화$|^text\\s*call$", Pattern.CASE_INSENSITIVE);
    private static final Pattern REPLY_HANDLE = Pattern.compile("^답장\\s*보내기|^send\\s*a?\\s*reply", Pattern.CASE_INSENSITIVE);

    boolean screeningStrong(List<Item> items, int w) {
        return strongWhy(items, w).startsWith("확실");
    }

    /** 스크리닝 화면인지와 그 까닭(진행 기록용): "확실 · 문구 o 표시 o 말풍선 o 입력 x" */
    String strongWhy(List<Item> items, int w) {
        boolean input = messageInput(findInput(items));
        boolean mark = false, bubble = false, phrase = false, textCall = false, reply = false;
        for (Item it : items) {
            if (!callPkg(it.pkg) || it.editable) continue;
            String lb = it.label().trim();
            if (!phrase && lb.length() <= 40 && STRONG_PHRASE.matcher(lb).find()) phrase = true;
            if (!textCall && TEXT_CALL_BTN.matcher(lb.replaceFirst("[,\\s]*(버튼|button)$", "")).find()) textCall = true;
            if (!reply && REPLY_HANDLE.matcher(lb).find()) reply = true;
            if (!mark && !it.clickable && lb.length() <= 40 && STRONG.matcher(lb).find()) mark = true;
            if (!bubble && !it.clickable && it.text.trim().length() >= 2 && !isChrome(it.text) && side(it, w) != null && !STRONG.matcher(it.text).find()) bubble = true;
        }
        boolean sure = input || phrase || (textCall && reply) || (mark && bubble);
        return (sure ? "확실" : "아님") + " · 문구 " + (phrase ? "o" : "x") + " 표시 " + (mark ? "o" : "x") + " 말풍선 " + (bubble ? "o" : "x")
            + " 입력 " + (input ? "o" : "x") + " 텍스트통화 " + (textCall ? "o" : "x") + " 답장 " + (reply ? "o" : "x");
    }

    private static final Pattern TAKE_OVER = Pattern.compile(
        "^(음성\\s*통화로\\s*전환|통화로\\s*전환|음성\\s*통화|음성으로\\s*(받기|전환|통화)|전화\\s*받기|받기|통화|통화하기|직접\\s*받기|직접\\s*통화|answer|answer\\s*call|switch\\s*to\\s*(voice|call)(\\s*call)?|take\\s*(the\\s*)?call)([,\\s]*(버튼|button))?$", Pattern.CASE_INSENSITIVE);

    /** 내가 넘겨받을 때 누를 단추(스크리닝 → 음성 통화). 사람이 'AI 멈추고 내가 통화'를 눌렀을 때만 쓴다 */
    static Item findTakeOver(List<Item> items) {
        Item fallback = null;
        for (Item it : items) {
            if (!callPkg(it.pkg) || it.editable) continue;
            for (String lb : new String[]{it.text.trim(), it.desc.trim()}) {
                if (lb.isEmpty() || lb.length() > 24 || !TAKE_OVER.matcher(lb).matches()) continue;
                if (it.clickable) return it;
                if (fallback == null) fallback = it;
            }
        }
        return fallback;
    }

    /** 어느 화면(알림창 포함, 이 앱 빼고)에든 통화 스크리닝 표시가 있나: 화면은 못 읽어도 스크리닝이 돌고 있다는 낌새 */
    private static final Pattern MARK_ANY = Pattern.compile(MARK.pattern() + "|어시스트|call\\s*assist", Pattern.CASE_INSENSITIVE);

    static boolean markAnywhere(List<Item> items) {
        for (Item it : items) {
            if (it.pkg.startsWith(SELF)) continue;
            String lb = it.label();
            if (lb.length() <= 60 && MARK_ANY.matcher(lb).find()) return true;
        }
        return false;
    }

    /**
     * 통화 스크리닝이 돌고 있다는 확실한 낌새(어느 화면이든, 이 앱 빼고): '스크리닝'이 든 짧은 글(설정 메뉴는 빼고), 또는 전화 화면의
     * '텍스트 통화' + '답장 보내기' 단추. '통화 어시스트'만으로는 아니다(내가 받은 보통 통화 화면에도 있다)
     */
    static boolean screeningSign(List<Item> items) {
        boolean textCall = false, reply = false;
        for (Item it : items) {
            if (it.pkg.startsWith(SELF)) continue;
            String lb = it.label().trim();
            if (lb.length() <= 60 && STRONG.matcher(lb).find() && !lb.contains("설정") && !lb.toLowerCase(java.util.Locale.ROOT).contains("setting")) return true;
            if (!callPkg(it.pkg)) continue;
            if (TEXT_CALL_BTN.matcher(lb.replaceFirst("[,\\s]*(버튼|button)$", "")).find()) textCall = true;
            if (REPLY_HANDLE.matcher(lb).find()) reply = true;
        }
        return textCall && reply;
    }

    /** 점검용 화면 구조: 전화 쪽 화면 요소를 한 줄씩(숫자는 #으로 가린다), 최대 maxChars 글자 */
    static String snapshot(List<Item> items, int w, int h, int maxChars) {
        StringBuilder b = new StringBuilder();
        Set<String> pk = new LinkedHashSet<>();
        for (Item it : items) if (!it.pkg.isEmpty()) pk.add(it.pkg);
        b.append("화면 ").append(w).append('x').append(h).append(" · 앱 ").append(String.join(", ", pk).replaceAll("[0-9]", "#")).append('\n');
        int n = 0;
        for (Item it : items) {
            if (!callPkg(it.pkg)) continue;
            String lb = it.label();
            if (lb.isEmpty() && !it.editable && !it.clickable) continue;
            Boolean s = side(it, w);
            String cls = it.cls.substring(it.cls.lastIndexOf('.') + 1);
            String id = it.id.isEmpty() ? "" : " #" + it.id.substring(it.id.indexOf('/') + 1);
            String line = (s == null ? "가" : s ? "왼" : "오") + " " + cls + id + (it.editable ? " [입력]" : "") + (it.clickable ? " [누름]" : "")
                + (it.hint.isEmpty() ? "" : " (" + cut(it.hint, 20) + ")") + " \"" + cut(lb, 40) + "\" "
                + pct(it.l, w) + "," + pct(it.t, h) + "-" + pct(it.r, w) + "," + pct(it.b, h);
            line = line.replaceAll("[0-9](?=[0-9]{2,})", "#");   // 세 자리 넘는 숫자(번호)는 가린다(위치 %는 두 자리라 남는다)
            if (b.length() + line.length() + 1 > maxChars) break;
            b.append(line).append('\n');
            if (++n >= 60) break;
        }
        return b.toString().trim();
    }

    private static String cut(String s, int n) {
        String t = s.replaceAll("\\s+", " ").trim();
        return t.length() <= n ? t : t.substring(0, n) + "…";
    }

    private static int pct(int v, int total) {
        return total <= 0 ? 0 : Math.max(0, Math.min(99, (int) Math.round(v * 100.0 / total)));
    }

    /** 상대가 말하는 중인가(다 말하기를 기다리는 말풍선이 있다): 이때는 끼어들지 않는다 */
    boolean callerTalking() { return !waitNorm.isEmpty(); }

    /** 삼성 비서가 제 말을 다 읽을 때(한 글자 0.15초로 넉넉히). 없으면 -1 */
    long assistBusyUntil() { return lastAssistAt < 0 ? -1 : lastAssistAt + 500 + Math.min(lastAssistLen, 120) * 150L; }

    /** 시험용: 지금까지 확정한 말풍선 */
    List<Bubble> seen() { return Collections.unmodifiableList(seen); }
}
EOF_SCREEN
cat > "$A/app/src/main/java/com/pinpoint/radar/ScreenDriver.java" <<'EOF_SDRIVER'
package com.pinpoint.radar;

import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;

/**
 * 삼성 통화 스크리닝 화면으로 하는 대화의 진행(안드로이드 없이 시험할 수 있게 CallAssistService에서 떼어 냈다).
 * 0.4초마다 tick(화면, 시각)을 부르면 앱이 할 일(Act)을 돌려준다: 글 넣기 · 누르기 · 키보드 보내기 · 통화 화면 앞으로 · 화면 켜기 · 끊기 · 그만두기.
 *  - 상대 말(ScreenChat이 다 말했다고 본 것)에 CallBrain이 대답 → 차례로 입력 칸에 넣고, 0.4초 뒤 보내기를 누른다(입력 칸이 비면 보낸 것)
 *  - 삼성 비서가 앞말을 읽는 동안(글자 수로 넉넉히 잰다)에는 다음 말을 보내지 않는다
 *  - 삼성 비서의 첫 안내가 끝나면(상대가 먼저 말하면 바로) '텍스트 통화'를 눌러 입력 칸을 연다: 그 뒤로는 삼성 비서가 묻지 않고 AI가 글로 대답한다.
 *    입력 칸이 열리기 전에 상대가 한 말은 모았다가 열리면 한 번에 대답한다(같은 질문에 여러 번 대답하지 않게)
 *  - 첫마디: 삼성 비서 안내가 끝나고 3초 동안 상대가 말이 없으면 소개. 상대가 먼저 말하면 첫 대답에 AI 비서라고 밝힌다
 *  - 끝낼 때: 마지막 말을 다 읽을 때까지 기다렸다가 끊는다
 *  - 보내기가 안 되면 키보드의 보내기, 그래도 안 되면 이 통화는 읽기만 한다(못 보낸 말은 기록에 '전하지 못함')
 *  - 내가 입력 칸에 직접 쓰거나, 스크리닝 화면이 사라지면(내가 받음) 끊지 않고 물러난다
 */
final class ScreenDriver {
    /** 앱이 할 일 */
    static final class Act {
        static final String SET_TEXT = "setText", PASTE = "paste", CLICK = "click", IME = "ime", SHOW = "show", WAKE = "wake", HANG_UP = "hangUp", FINISH = "finish";
        final String kind;
        final int idx;       // 화면 요소 번호(ScreenChat.Item.idx)
        final int climb;     // 누를 수 없으면 몇 단계 위 부모까지 올라가 누를지(-1: 화면을 직접 먼저 누른다)
        final String text;   // 넣을 글 · 끝난 까닭

        Act(String kind, int idx, int climb, String text) {
            this.kind = kind;
            this.idx = idx;
            this.climb = climb;
            this.text = text;
        }

        @Override
        public String toString() { return kind + (idx >= 0 ? "#" + idx : "") + (text == null ? "" : ":" + text); }
    }

    static final String BYE_LONG = "통화가 길어져서 이만 끊을게요. 말씀하신 거 꼭 전해 드릴게요.";

    final CallBrain brain;
    final ScreenChat chat;
    final Map<String, Object> diag = new LinkedHashMap<>();
    private final List<String> notes = new ArrayList<>();     // 진행 기록에 남길 일(앱이 tick마다 가져간다)
    private final List<String> pending = new ArrayList<>();   // 입력 칸이 열리기 전에 상대가 한 말(열리면 한 번에 대답)
    private final Map<String, String> kinds = new HashMap<>();   // 보낼 차례에 있는 말 → 대답 종류(상대가 또 말하면 버릴지 합칠지 정한다)
    private String carry;            // 못 보낸 앞 대답 가운데 이번 대답 앞에 붙일 것(묻는 꼬리는 뗀 것)
    private String carryMsg;         // 못 보낸 용건 받았다는 대답: 이번 대답이 끝인사일 때만 앞에 붙인다(끊기 전에 받았다고 알려 주게)
    private boolean disclosedSent;   // AI라고 밝힌 말을 실제로 보냈다
    private boolean byeSent;         // 끝인사를 실제로 보냈다(그 뒤 상대가 또 말해도 같은 인사를 되풀이하지 않는다)
    // 상대가 또 말해도 버리지 않을 대답: 물은 것에 한 대답 · 급하다 · 돈 · 연락 달라는 말을 받았다는 대답
    private static final Set<String> KEEP_KINDS = new HashSet<>(Arrays.asList("ai", "recq", "when", "money", "urgent", "callback"));
    private static final Set<String> MSG_KINDS = new HashSet<>(Arrays.asList("message", "just", "later"));
    private final boolean clicked;   // 이 앱이 '통화 스크리닝' 단추를 눌러 시작했다(삼성이 스스로 받은 것이 아니다)
    private final long startAt, maxMs;
    private final ArrayDeque<String> outbox = new ArrayDeque<>();
    private String sending, endWhy = "", byeText;
    private long lastAct, speakUntil, endAt, sendAt, revealAt, uiLostAt, clickDue, confirmAt, uiSeenAt = -1;
    private int sendTries, reveals, confirms, userTyping, pasteTries, notShown;
    private String lastSent;   // 마지막으로 보낸 글: 몇 초 안에 화면에 말풍선으로 뜨는지 본다(안 뜨면 진행 기록에)
    private long lastSentAt;
    private boolean revealMissNoted;
    private int talkSnaps;          // 대화 중에 남긴 화면 구조 수(15초 · 35초)
    private long viewNoteAt;        // '보이는 줄' 기록을 마지막으로 남긴 때
    private String viewNoteLast = "";
    int sentCount, heardCount;
    private boolean introDone, disclosed, ending, timeUp, ownerDone, inputSeen, uiSeen, observer, shownOnce, done;

    // ---------- Gemini(내 키가 있을 때) ----------
    /** 통화 내용을 보여 주고 이어서 할 말을 묻는다(백그라운드에서). 대답은 llmAnswer로 돌려준다 */
    interface Llm {
        void ask(int seq, List<String[]> talk, boolean disclosed);
    }

    Llm llm;                    // null이면 대화 규칙으로만 대답한다
    long llmWaitMs = 5000;      // 이만큼 기다려도 대답이 없으면 규칙 대답을 보낸다
    private int llmSeq, llmCounter;   // 기다리는 물음 번호(0: 없음) · 지금까지 물은 수
    private CallBrain.Reply llmRules;  // Gemini를 기다리는 동안 쥐고 있는 규칙 대답(늦거나 안 되면 이것을 보낸다)
    private long llmAskAt;
    private boolean llmOff;     // 이 통화에서는 더 묻지 않는다(키가 틀림 · 인터넷 없음 · 무료 한도)
    final List<String[]> talk = new ArrayList<>();   // Gemini에게 보여 줄 통화 내용 {누구, 말}: 삼성 비서 · 상대 · 나(실제로 보낸 말만)
    String memo = "";           // Gemini가 정리한 주인에게 전할 말(가장 최근 것)
    boolean llmUrgent, llmCallback, llmSpam, llmScam;
    int llmUsed, llmFails;

    /** Gemini 대답을 기다리는 중 */
    boolean thinking() { return llmRules != null; }

    private void addTalk(String who, String text) {
        if (text == null || ScreenChat.norm(text).isEmpty()) return;
        if (!talk.isEmpty()) {   // 삼성 비서 말이 읽는 만큼 늘어나며 뜨면 늘어난 것으로 바꾼다
            String[] last = talk.get(talk.size() - 1);
            if (last[0].equals(who) && "삼성 비서".equals(who) && ScreenChat.norm(text).startsWith(ScreenChat.norm(last[1]))) {
                last[1] = text;
                return;
            }
        }
        talk.add(new String[]{who, text.trim()});
        if (talk.size() > 80) talk.remove(0);
    }

    /**
     * 고칠 때 쓸 기록: 스크리닝 화면을 본 뒤 15초 · 35초에 화면 구조와 '누구의 말로 읽었나'를 남기고,
     * 아직 상대 말을 하나도 못 읽었으면 10초마다 보이는 줄 수를 진행 기록에 남긴다
     */
    private void diagnose(List<ScreenChat.Item> items, int w, int h, long now) {
        long since = now - uiSeenAt;
        if ((talkSnaps == 0 && since >= 15000) || (talkSnaps == 1 && since >= 35000)) {
            talkSnaps++;
            diag.put("snapTalk" + talkSnaps, ScreenChat.snapshot(items, w, h, 2400) + "\n-- 읽은 말 --\n" + chat.viewText());
        }
        if (heardCount == 0 && since >= 8000 && now - viewNoteAt >= 10000) {
            int them = 0, us = 0;
            for (ScreenChat.Bubble bb : chat.lastView) {
                if (bb.them) them++;
                else us++;
            }
            int texts = 0;
            for (ScreenChat.Item it : items) if (ScreenChat.callPkg(it.pkg) && !it.text.trim().isEmpty()) texts++;
            String v = "화면에서 읽은 줄: 상대 " + them + " · 삼성/AI " + us + " (통화 화면의 글 " + texts + "개)";
            if (!v.equals(viewNoteLast)) {
                viewNoteLast = v;
                note(v);
            }
            viewNoteAt = now;
        }
    }

    /** 상대 말에 대한 대답: Gemini가 있으면 묻고(그동안 규칙 대답은 쥐고 있다), 없으면 바로 규칙 대답 */
    private void answer(CallBrain.Reply r, long now) {
        if (r == null) return;
        boolean says = r.say != null && !r.say.trim().isEmpty();
        if (llm == null || llmOff || timeUp || ownerDone || brain.phishing || !says || (ending && r.end && byeSent)) {
            reply(r);   // 사기로 보이는 말 · 말없이 끊는 녹음 광고는 규칙대로
            return;
        }
        if (llmRules != null) dropHeld();
        llmRules = r;
        llmSeq = ++llmCounter;
        llmAskAt = now;
        try {
            llm.ask(llmSeq, new ArrayList<>(talk), willDisclose());
        } catch (Throwable e) {
            llmRules = null;
            llmSeq = 0;
            llmOff = true;
            note("Gemini에 묻지 못함(" + e.getClass().getSimpleName() + ") → 규칙 대답");
            reply(r);
        }
    }

    /** 상대가 AI라는 말을 듣게 되나: 이미 보냈거나, 보낼 차례에 있다(못 보낸 앞 대답에 붙인 것은 Gemini 대답에는 안 붙으니 빼고) */
    private boolean willDisclose() {
        if (disclosedSent || (sending != null && sending.contains("AI"))) return true;
        for (String x : outbox) if (x.contains("AI")) return true;
        return false;
    }

    /** 쥐고 있던 규칙 대답을 버린다(기록에서도 뺀다) */
    private void dropHeld() {
        if (llmRules == null) return;
        if (llmRules.say != null && !llmRules.say.trim().isEmpty()) brain.dropAi(llmRules.say);
        llmRules = null;
        llmSeq = 0;
    }

    /** Gemini의 대답이 왔다(앱이 메인 스레드에서 부른다) */
    void llmAnswer(int seq, Gem.Answer a, long now) {
        if (a != null && a.ok && seq == llmCounter && !a.memo.isEmpty()) memo = a.memo;   // 가장 최근 물음의 정리는 늦게 와도 쓴다
        if (done || seq == 0 || seq != llmSeq || llmRules == null) return;   // 늦게 왔다(그새 상대가 또 말했거나 규칙 대답을 보냈다)
        CallBrain.Reply rules = llmRules;
        llmRules = null;
        llmSeq = 0;
        if (a == null || !a.ok) {
            llmFails++;
            String why = a == null ? "대답 없음" : a.why();
            diag.put("llmErr", why);
            note("Gemini: " + why + (a != null && !a.detail.isEmpty() ? " (" + shortLabel(a.detail) + ")" : "") + " → 규칙 대답");
            if (a != null && ("key".equals(a.error) || "net".equals(a.error) || "quota".equals(a.error))) llmOff = true;   // 이 통화에서는 더 묻지 않는다
            diag.put("llmFails", llmFails);
            reply(rules);
            return;
        }
        llmUsed++;
        diag.put("llm", a.model);
        diag.put("llmUsed", llmUsed);
        if (a.urgent) llmUrgent = true;
        if (a.callback) llmCallback = true;
        if (a.spam) llmSpam = true;
        if (a.scam) llmScam = true;
        if (!a.spam && !a.scam && !a.end) brain.notSales();   // 규칙이 광고로 봤어도 Gemini는 아니라고 봤다
        note("Gemini 대답 " + String.format(java.util.Locale.ROOT, "%.1f", a.ms / 1000.0) + "초 · " + a.say.length() + "자" + (a.end ? " · 끝인사" : ""));
        brain.swapAi(rules.say, a.say);
        reply(new CallBrain.Reply(a.say, a.end || a.scam, "llm", null), true);
    }

    ScreenDriver(CallBrain brain, ScreenChat chat, boolean clicked, long now, long maxMs) {
        this.brain = brain;
        this.chat = chat;
        this.clicked = clicked;
        this.startAt = this.lastAct = now;
        this.maxMs = maxMs;
        diag.put("via", "screen");
    }

    boolean done() { return done; }

    boolean observer() { return observer; }

    /** 진행 기록에 남길 일을 가져간다(가져가면 비운다) */
    List<String> takeNotes() {
        List<String> out = new ArrayList<>(notes);
        notes.clear();
        return out;
    }

    private void note(String s) {
        if (notes.size() < 30) notes.add(s);
    }

    private static String shortLabel(String s) {
        String t = s == null ? "" : s.replaceAll("\\s+", " ").trim();
        return t.length() <= 20 ? t : t.substring(0, 20) + "…";
    }

    /** 삼성 비서가 이 앱의 말을 읽는 중(이라고 보는 때) */
    boolean speaking(long now) { return sending != null || now < speakUntil; }

    /** 한 번: 화면을 보고 할 일을 정한다 */
    List<Act> tick(List<ScreenChat.Item> items, int w, int h, long now, boolean screenOn) {
        List<Act> acts = new ArrayList<>();
        if (done) return acts;
        boolean ui = chat.screeningUi(items, w);
        ScreenChat.Item input = ScreenChat.findInput(items);
        if (input != null && !ui) {
            if (reveals > 0 || inputSeen) ui = true;   // '텍스트 통화'로 연 입력 칸이다(텍스트 통화 화면에는 스크리닝 표시가 없을 수 있다)
            else input = null;                         // 통화 키패드 숫자 칸 같은 것
        }
        if (ui) {
            if (!uiSeen) {
                uiSeen = true;
                uiSeenAt = now;
                diag.put("ui", "seen");
                diag.put("snapUi", ScreenChat.snapshot(items, w, h, 1500));   // 처음 본 스크리닝 화면(단추 이름을 맞추려고)
                note("스크리닝 화면 봄");
            }
            uiLostAt = 0;
        }
        if (input != null && !inputSeen) {
            inputSeen = true;
            diag.put("input", "found");
            if (!diag.containsKey("snap")) diag.put("snap", ScreenChat.snapshot(items, w, h, 1500));
            note("입력 칸 찾음" + (reveals > 0 ? " (‘" + shortLabel(String.valueOf(diag.get("reveal"))) + "’ 누른 뒤)" : ""));
        }
        if (!uiSeen) {   // 아직 스크리닝 화면을 못 봤다: 3초 뒤 통화 화면을 앞으로. 15초 동안 끝내 못 보면 그만둔다
            if (now - startAt > 3000 && !shownOnce) {
                shownOnce = true;
                acts.add(new Act(Act.SHOW, -1, 0, null));
            }
            if (now - startAt > 15000) {
                diag.put("ui", "none");
                diag.put("snap", ScreenChat.snapshot(items, w, h, 1500));
                note("15초 동안 스크리닝 화면을 못 봄");
                // 이 앱이 단추를 눌렀는데 그 화면이 한 번도 안 보였다: 보통 통화로 받아진 것일 수 있어 끊는다(상대가 아무도 없는 전화를 붙들지 않게).
                // 다만 알림 같은 곳에 스크리닝 표시가 있거나 삼성이 스스로 받은 통화면 끊지 않고 물러난다
                boolean callUi = false;   // 전화 화면을 읽을 수는 있었나(화면이 꺼졌거나 아무것도 못 읽었으면 끊지 않는다: 상대를 잘못 끊지 않게)
                for (ScreenChat.Item it : items) if (ScreenChat.callPkg(it.pkg)) { callUi = true; break; }
                if (clicked && screenOn && callUi && !ScreenChat.markAnywhere(items)) end(acts, Act.HANG_UP, "통화 스크리닝 화면이 안 보여서 끊음");
                else end(acts, Act.FINISH, "통화 스크리닝 화면을 읽지 못함");
                return acts;
            }
        } else if (!ui && !screenOn) {   // 화면이 꺼져서 안 보인다(전원 단추 등): 내가 받은 게 아니다. 다시 켠다
            acts.add(new Act(Act.WAKE, -1, 0, null));
            uiLostAt = 0;
        } else if (!ui) {   // 보이던 스크리닝 화면이 사라졌다: 내가 받았거나(음성 통화로 바꿈) 다른 화면으로 갔다
            if (uiLostAt == 0) {
                uiLostAt = now;
                acts.add(new Act(Act.SHOW, -1, 0, null));
            } else if (now - uiLostAt > 6000) {
                note("스크리닝 화면이 사라짐(직접 받은 것으로 봄)");
                end(acts, Act.FINISH, "직접 통화");
                return acts;
            }
        }
        // 내가 입력 칸에 직접 쓰기 시작했다(이 앱이 넣은 글이 아니다): 두 번 이어 보면 AI는 물러난다
        if (input != null && sending == null && !ScreenChat.norm(input.text).isEmpty() && !chat.isOurs(input.text)) {
            if (++userTyping >= 2) {
                end(acts, Act.FINISH, "직접 대화(내가 입력함)");
                return acts;
            }
        } else {
            userTyping = 0;
        }
        List<String> saidNow = chat.update(items, w, h, now);
        for (String[] ln : chat.lastLines) addTalk(ln[0], ln[1]);
        if (uiSeen) diagnose(items, w, h, now);
        for (String said : saidNow) {
            lastAct = now;
            heardCount++;
            introDone = true;
            note("상대 말 " + heardCount + " · " + said.length() + "자" + (!inputSeen && !observer ? " (입력 칸 열리면 대답)" : ""));
            if (!inputSeen && !observer) pending.add(said);   // 아직 글로 대답할 수 없다: 모았다가 한 번에
            else if ((!outbox.isEmpty() || (sending != null && clickDue > 0) || llmRules != null) && !timeUp && !ownerDone && brain.isReaction(said)) {
                brain.noteHeard(said);   // 못 보낸 대답이 있는데 "네" · "여보세요?" 같은 맞장구만 했다: 그 대답을 그대로 보낸다
                note("맞장구라 앞 대답을 그대로 보냄");
            } else {
                supersede();   // 그새 또 말했다: 못 보낸 앞 대답은 버리거나(맞장구 · 인사) 이번 대답에 합친다(물은 것에 한 대답)
                answer(brain.heard(said), now);
            }
        }
        if ((inputSeen || observer) && !pending.isEmpty()) flushPending(now);
        if (llmRules != null && now - llmAskAt >= llmWaitMs) {   // Gemini가 늦다: 쥐고 있던 규칙 대답을 보낸다
            CallBrain.Reply held = llmRules;
            llmRules = null;
            llmSeq = 0;
            llmFails++;
            diag.put("llmFails", llmFails);
            diag.put("llmErr", "늦음");
            note("Gemini가 " + (llmWaitMs / 1000) + "초 안에 대답하지 않아 규칙 대답을 보냄");
            reply(held);
        }
        takeOver(items, input, w, h, now, acts);
        if (done) return acts;
        if (lastSent != null && now - lastSentAt > 6000) {   // 보낸 지 6초가 지나도 말풍선이 안 떴다: 진행 기록에
            if (!chat.shown(lastSent)) {
                notShown++;
                diag.put("notShown", notShown);
                note("보낸 글이 6초가 지나도 화면에 안 보여요(상대가 못 들었을 수 있어요)");
            }
            lastSent = null;
        }
        if (!introDone) {   // 첫마디: 삼성 비서 안내가 끝나고 3초 동안 상대가 말이 없으면(안내가 안 보이면 8초 뒤)
            if (chat.callerSeen > 0) introDone = true;
            else {
                long at = chat.firstUsAt >= 0 ? chat.firstUsAt + 3000 + chat.firstUsLen * 170L : startAt + 8000;
                if (now >= at && (uiSeen || now - startAt > 8000)) {
                    introDone = true;
                    lastAct = now;
                    String intro = brain.screenIntro();
                    outbox.add(intro);
                    kinds.put(intro, "intro");
                    if (intro.contains("AI")) disclosed = true;
                }
            }
        }
        if (introDone && inputSeen && !ending && outbox.isEmpty() && sending == null && now > speakUntil && now - lastAct > 14000) {
            lastAct = now;   // 오래 조용하면 묻는다(CallBrain이 몇 번 뒤 인사하고 끊는다)
            reply(brain.silence());
        }
        if (!timeUp && !ownerDone && now - startAt >= maxMs) {   // 너무 길다: 못 보낸 대답은 접고 인사하고 끊는다(그 뒤의 말에는 대답하지 않는다)
            timeUp = true;
            if (llmRules != null) {
                unsent(llmRules.say);
                llmRules = null;
                llmSeq = 0;
            }
            while (!outbox.isEmpty()) unsent(outbox.poll());
            outbox.add(BYE_LONG);
            ending = true;
            endAt = 0;
            endWhy = "시간 초과";
        }
        pump(items, input, now, w, h, acts);
        if (done) return acts;
        if (ending && outbox.isEmpty() && sending == null && endAt == 0) endAt = Math.max(now, speakUntil) + 800;   // 말없이 끊을 때(녹음된 광고)도
        if (ending && outbox.isEmpty() && sending == null && now >= endAt) end(acts, Act.HANG_UP, endWhy);
        return acts;
    }

    /**
     * 대답을 보낼 차례에 넣는다. 끝인사를 한 뒤에 상대가 또 말해서("잠깐만요") AI가 끊지 않는 대답을 하면 다시 이어 간다
     * (아직 못 보낸 끝인사는 접는다). 시간이 다 된 뒤에는 더 대답하지 않는다
     */
    private void reply(CallBrain.Reply r) { reply(r, false); }

    private void reply(CallBrain.Reply r, boolean fromLlm) {
        if (r == null) return;
        boolean says = r.say != null && !r.say.trim().isEmpty();
        if (timeUp || ownerDone) {   // 끝낼 말을 이미 정했다(시간 초과 · 내가 '곧 전화한다고' 고름): 더 대답하지 않는다
            if (says) unsent(r.say);
            return;
        }
        if (ending && r.end && byeSent) {   // 끝인사(광고 거절 · 사기 끊기 포함)를 이미 보냈다: 또 인사하지 않고 그대로 끊는다
            if (says) brain.dropAi(r.say);
            return;
        }
        if (ending && !r.end && says) {
            ending = false;
            endAt = 0;
            endWhy = "";
            byeSent = false;
            if (byeText != null && outbox.remove(byeText)) {
                unsent(byeText);
                if (byeText.contains("AI")) disclosed = outbox.stream().anyMatch(x -> x.contains("AI"));   // 접은 끝인사에 AI라고 밝힌 말이 있었다
            }
            byeText = null;
        }
        String pre = fromLlm ? null : carry;   // Gemini는 앞말까지 다 보고 대답했다: 못 보낸 앞 대답을 붙이지 않는다
        if (!fromLlm && r.end && carryMsg != null) pre = pre == null ? carryMsg : pre + " " + carryMsg;   // 끝인사 앞에는 용건 받았다는 말도
        if (says && pre != null) r = brain.joinAfter(pre, r);   // 못 보낸 앞 대답을 앞에 붙여 한 번에
        carry = null;
        carryMsg = null;
        if (fromLlm) disclosed = willDisclose();   // 못 보낸 앞 대답(AI라고 밝힌 말)은 Gemini 대답에 붙지 않는다
        if (says && !disclosed) r = brain.disclosed(r);   // 아직 AI라고 밝힌 말을 보낸 적이 없다: 이번 말에 붙인다(말없는 대답이면 다음 말에)
        if (says && r.say.contains("AI")) disclosed = true;
        if (says) {
            outbox.add(r.say);
            kinds.put(r.say, r.kind == null ? "" : r.kind);
        }
        if (r.end) {
            if (!ending) endAt = 0;
            ending = true;
            endWhy = "AI가 인사하고 끊음";
            byeText = says ? r.say : null;
        }
    }

    /**
     * 내가 알림에서 고른 말('곧 전화한다고 전하기'): 보낼 차례에 넣고 그 말을 마지막으로 끊는다.
     * 아직 안 보낸 끝인사가 있으면 접는다(인사 뒤에 다시 말하지 않게). 그 뒤 상대 말에는 더 대답하지 않는다
     */
    boolean canOwnerSay() { return !(done || observer || timeUp || ownerDone); }

    boolean ownerSays(CallBrain.Reply r, long now) {
        if (done || observer || timeUp || ownerDone || r == null || r.say == null || r.say.trim().isEmpty()) return false;
        ownerDone = true;
        if (llmRules != null) {
            unsent(llmRules.say);
            llmRules = null;
            llmSeq = 0;
        }
        if (byeText != null && outbox.remove(byeText)) {
            unsent(byeText);
            if (byeText.contains("AI")) disclosed = outbox.stream().anyMatch(x -> x.contains("AI"));
        }
        byeText = null;
        if (!disclosed) r = brain.disclosed(r);
        if (r.say.contains("AI")) disclosed = true;
        outbox.add(r.say);
        introDone = true;
        lastAct = now;
        ending = true;
        endAt = 0;
        endWhy = "곧 전화한다고 전하고 끊음";
        diag.put("owner", "soon");
        return true;
    }

    /**
     * 삼성 비서 대신 AI가 말할 수 있게 입력 칸을 연다: 스크리닝 화면이 보이고 삼성 비서의 첫 안내를 다 읽으면(상대가 먼저 말했거나
     * 할 말이 생기면 바로) '텍스트 통화'(없으면 '답장 보내기')를 누른다. 2초 간격으로 세 번까지. 누른 뒤 확인 창이 뜨면 누른다.
     * 스크리닝 화면을 본 지 16초가 지나도 입력 칸이 없으면 이 통화는 상대 말만 적는다(읽기만)
     */
    private void takeOver(List<ScreenChat.Item> items, ScreenChat.Item input, int w, int h, long now, List<Act> acts) {
        if (inputSeen || observer || done || input != null || !uiSeen) return;
        if (reveals > 0 && confirms < 2 && now - revealAt >= 900 && now - revealAt <= 6000 && now - confirmAt >= 1200) {
            ScreenChat.Item cf = ScreenChat.findConfirm(items);
            if (cf != null) {
                confirmAt = now;
                confirms++;
                diag.put("confirm", cf.label());
                note("‘" + shortLabel(cf.label()) + "’ 누름(확인 창)");
                acts.add(new Act(Act.CLICK, cf.idx, confirms == 2 ? -1 : 0, "confirm"));   // 두 번째는 화면을 직접
                return;
            }
        }
        if (reveals > 0 && !diag.containsKey("snapReveal") && now - revealAt >= 2500) diag.put("snapReveal", ScreenChat.snapshot(items, w, h, 1500));   // 누른 뒤 화면
        boolean want = now >= takeAt() || !pending.isEmpty() || !outbox.isEmpty();
        if (want && reveals < 3 && now - revealAt >= 2000) {
            ScreenChat.Item rv = ScreenChat.findReveal(items);
            if (rv != null) {
                revealAt = now;
                reveals++;
                diag.put("reveal", rv.label());
                note("‘" + shortLabel(rv.label()) + "’ 누름" + (reveals > 1 ? " · " + reveals + "번째" : "") + " (AI가 글로 대답하려고)");
                // 두 번째는 화면을 직접 먼저 누른다(climb -1): 접근성 누르기를 '됐다'고 답하고 말없이 무시하는 단추가 있다
                acts.add(new Act(Act.CLICK, rv.idx, reveals == 2 ? -1 : rv.clickable ? 0 : 1, "reveal"));
                return;
            }
            if (!revealMissNoted && now - uiSeenAt > 6000) {
                revealMissNoted = true;
                note("‘텍스트 통화’ 단추가 안 보여요");
                if (!diag.containsKey("snapReveal")) diag.put("snapReveal", ScreenChat.snapshot(items, w, h, 1500));
            }
        }
        if (now - uiSeenAt > 16000 && (reveals >= 3 || now - revealAt > 6000)) {
            diag.put("input", "none");
            if (!diag.containsKey("snap")) diag.put("snap", ScreenChat.snapshot(items, w, h, 1500));
            observer = true;
            note("입력 칸을 못 찾아 상대 말만 적어요");
            if (!pending.isEmpty()) flushPending(now);
        }
    }

    /** 삼성 비서가 안내(와 질문)를 다 읽었을 때. 상대가 먼저 말했으면 바로(그 말에 AI가 대답해야 한다) */
    private long takeAt() {
        if (chat.callerSeen > 0) return uiSeenAt;
        long cap = uiSeenAt + 10000;   // 삼성 비서가 같은 질문을 되풀이해도 10초 뒤에는 AI가 넘겨받는다(안 그러면 끝없이 기다린다)
        long busy = chat.assistBusyUntil();   // 삼성 비서의 마지막 말(글이 늘어나며 뜨면 늘어난 만큼)
        if (busy >= 0) return Math.min(cap, Math.max(uiSeenAt + 1500, busy));
        if (chat.firstUsAt >= 0) return Math.min(cap, Math.max(uiSeenAt + 1500, chat.firstUsAt + 1200 + Math.min(chat.firstUsLen, 80) * 150L));
        return uiSeenAt + 3500;
    }

    /**
     * 상대가 또 말했는데 앞 대답을 아직 못 보냈다(삼성 비서가 앞말을 읽는 중 · 상대가 말하는 중): 늦은 대답을 차례로 보내면 대화가 한 박자씩 밀린다.
     * 맞장구 · 인사 · 소개 · 끝인사는 버리고(소개는 다음 대답에 다시 붙는다), 물은 것에 한 대답은 묻는 꼬리를 떼어 이번 대답 앞에 붙인다.
     * 입력 칸에 넣기만 하고 아직 보내기를 안 누른 글도 같이 정리한다. 시간 초과 인사 · 내가 고른 말은 건드리지 않는다
     */
    private void supersede() {
        if (timeUp || ownerDone) return;
        if (llmRules != null) {   // Gemini를 기다리던 앞 대답: 못 보낸 대답처럼 정리한다(새 물음은 앞말까지 다 본다)
            CallBrain.Reply held = llmRules;
            llmRules = null;
            llmSeq = 0;
            if (held.say != null && !held.say.trim().isEmpty()) {
                outbox.addLast(held.say);
                kinds.put(held.say, held.kind == null ? "" : held.kind);
            }
        }
        if (sending != null && clickDue > 0) {   // 넣기만 했다(다음 글을 넣으면 덮인다)
            outbox.addFirst(sending);
            sending = null;
            clickDue = 0;
            sendTries = 0;
        }
        if (outbox.isEmpty()) return;
        StringBuilder keep = new StringBuilder(), msg = new StringBuilder();
        int dropped = 0, kept = 0;
        for (String x : outbox) {
            boolean bye = x.equals(byeText);
            String k = kinds.getOrDefault(x, "");
            brain.dropAi(x);
            if (bye) {
                byeText = null;
                ending = false;
                endAt = 0;
                endWhy = "";
            }
            String c = "";
            if (!bye && KEEP_KINDS.contains(k) && !("ai".equals(k) && disclosedSent)) {   // AI냐는 물음: 이미 AI라고 밝힌 말을 보냈으면 버린다
                c = CallBrain.stripPrompt(disclosedSent && "when".equals(k) ? brain.dropStatus(x) : x);
                if (!c.isEmpty()) keep.append(keep.length() > 0 ? " " : "").append(c);
            } else if (!bye && MSG_KINDS.contains(k)) {
                c = CallBrain.stripPrompt(x);
                if (!c.isEmpty()) msg.append(msg.length() > 0 ? " " : "").append(c);
            }
            if (!c.isEmpty()) kept++;
            else dropped++;
        }
        outbox.clear();
        kinds.clear();
        carry = keep.length() > 0 ? keep.toString() : null;
        carryMsg = msg.length() > 0 ? msg.toString() : null;
        disclosed = disclosedSent || (carry != null && carry.contains("AI"));
        note("상대가 또 말해서 못 보낸 대답 " + (dropped > 0 ? dropped + "개 버림" : "") + (dropped > 0 && kept > 0 ? " · " : "") + (kept > 0 ? kept + "개는 다음 대답에 붙임" : ""));
    }

    /**
     * 입력 칸이 열리기 전에 들은 말(삼성 비서에게 한 말)에 대답 하나로 답한다.
     * '네' · '아니' · '여보세요?' · '누구세요?' 같은 반응은 삼성 비서의 물음에 한 것이라 기록에만 남기고(끝인사로 받지 않는다),
     * 나머지는 한 줄씩 CallBrain에 주되 마지막 대답만 보낸다(앞 대답은 보내지 않았으니 기록에서 뺀다).
     * 반응뿐이었으면 소개를 한다
     */
    private void flushPending(long now) {
        List<String> lines = new ArrayList<>(pending);
        pending.clear();
        CallBrain.Reply last = null;
        boolean closed = false;
        for (String line : lines) {
            if (closed || brain.isReaction(line)) {   // 끝인사를 정한 뒤의 말 · 삼성 비서에게 한 반응: 기록만
                brain.noteHeard(line);
                continue;
            }
            CallBrain.Reply r = brain.heard(line);
            if (r == null) continue;
            if (last != null && last.say != null && !last.say.trim().isEmpty()) brain.dropAi(last.say);
            last = r;
            closed = r.end;   // 광고 거절 · 끝인사: 뒤의 말에는 대답하지 않는다
        }
        if (last != null && (last.end || (last.say != null && !last.say.trim().isEmpty()))) {
            answer(last, now);
            return;
        }
        if (!timeUp && !ownerDone && !ending) {   // 반응뿐이었다: 누구인지 · 왜 대신 받았는지부터
            String intro = brain.screenIntro();
            if (llm != null && !llmOff && !lines.isEmpty()) {   // Gemini가 상대 반응("싫어" 같은)까지 보고 첫마디를 짓는다
                answer(new CallBrain.Reply(intro, false, "intro", null), now);
                return;
            }
            outbox.add(intro);
            kinds.put(intro, "intro");
            if (intro.contains("AI")) disclosed = true;
        }
    }

    /** 보내기: 글 넣기 → 다음 번(0.4초 뒤)에 보내기 누르기 → 입력 칸이 비면 보낸 것 */
    private void pump(List<ScreenChat.Item> items, ScreenChat.Item input, long now, int w, int h, List<Act> acts) {
        if (observer) {
            while (!outbox.isEmpty()) unsent(outbox.poll());
            if (ending && endAt == 0) endAt = now + 1500;
            return;
        }
        if (sending != null) {
            if (clickDue > 0 && now >= clickDue && chat.callerTalking()) {   // 상대가 말하는 중: 끼어들지 않고 다 말할 때까지 보내기를 미룬다
                clickDue = now + 400;
                sendAt = now;
                return;
            }
            if (clickDue > 0 && now >= clickDue && input != null && pasteTries == 0 && !typedIn(input, sending)) {   // 넣은 글이 입력 칸에 안 보인다: 붙여넣기로 한 번 더
                pasteTries = 1;
                clickDue = now + 450;
                note("입력 칸에 글이 안 보여 붙여넣기로 다시");
                diag.put("typedBy", "paste");
                acts.add(new Act(Act.PASTE, input.idx, 0, sending));
                return;
            }
            if (clickDue > 0 && now >= clickDue) {   // 글을 넣은 뒤에야 보내기 단추가 켜지는 화면이 있어 한 번 쉬고 누른다
                clickDue = 0;
                ScreenChat.Item send = ScreenChat.findSend(items, input);
                if (send != null) acts.add(new Act(Act.CLICK, send.idx, 1, "send"));
                else if (input != null) {
                    acts.add(new Act(Act.IME, input.idx, 0, null));
                    sendTries = 3;
                    diag.put("sendHow", "ime");
                }
                return;
            }
            if (clickDue > 0) return;   // 아직 보내기를 누르기 전(입력 칸이 넣은 글을 안 보여 주는 화면에서 '비었다 = 보냈다'로 잘못 세지 않게)
            boolean cleared = input == null || ScreenChat.norm(input.text).isEmpty() || !ScreenChat.norm(input.text).equals(ScreenChat.norm(sending));
            if (cleared) {
                sentCount++;
                lastSent = sending;
                lastSentAt = now;
                addTalk("나", sending);
                if (sending.contains("AI")) disclosedSent = true;
                if (sending.equals(byeText)) byeSent = true;
                if (!diag.containsKey("sendHow")) diag.put("sendHow", "button");
                speakUntil = now + 1500 + sending.length() * 170L;   // 삼성 비서가 읽는 동안(한국어 초당 5~6자, 넉넉히)
                if (ending) endAt = speakUntil + 800;
                sending = null;
            } else if (now - sendAt > 1500 && sendTries == 1) {   // 보내기를 눌러도 그대로: 이번에는 보내기 단추를 화면에서 직접 누른다(누르기를 말없이 무시하는 단추)
                sendTries = 2;
                sendAt = now;
                ScreenChat.Item send = ScreenChat.findSend(items, input);
                if (send != null) {
                    acts.add(new Act(Act.CLICK, send.idx, -1, "send"));
                    diag.put("sendHow", "tap");
                } else {
                    sendTries = 3;
                    acts.add(new Act(Act.IME, input.idx, 0, null));
                    diag.put("sendHow", "ime");
                }
            } else if (now - sendAt > 1500 && sendTries == 2) {   // 그래도 그대로: 키보드의 보내기(엔터)
                sendTries = 3;
                sendAt = now;
                acts.add(new Act(Act.IME, input.idx, 0, null));
                diag.put("sendHow", "ime");
            } else if (now - sendAt > 1500) {   // 끝내 못 보냄: 이 통화는 읽기만 한다
                failSend(items, w, h, "fail");
            }
            return;
        }
        if (outbox.isEmpty() || now < speakUntil - 300 || now < chat.assistBusyUntil() || chat.callerTalking()) return;   // 삼성 비서가 앞말(제 말도)을 다 읽고, 상대가 말을 마친 뒤에
        if (input == null) return;   // 입력 칸이 열릴 때까지(takeOver가 연다. 한 번 보였다가 사라졌으면 다시 보일 때까지)
        String text = outbox.poll();
        pasteTries = 0;
        note("보냄 " + (sentCount + 1) + " · " + text.length() + "자");
        acts.add(new Act(Act.SET_TEXT, input.idx, 0, text));
        chat.sent(text);   // 화면에 다시 보이면 우리 말로 친다
        sending = text;
        sendAt = now;
        sendTries = 1;
        clickDue = now + 250;
    }

    /** 넣은 글이 입력 칸에 보이나(입력 칸이 글을 안 알려 주는 화면도 있어, 비어 있지 않고 다른 글이면 안 보이는 것으로) */
    private static boolean typedIn(ScreenChat.Item input, String text) {
        String have = ScreenChat.norm(input.text), want = ScreenChat.norm(text);
        if (want.isEmpty()) return true;
        if (have.isEmpty()) return false;
        return have.contains(want) || (want.contains(have) && have.length() >= want.length() * 0.6);
    }

    /** 앱이 할 일을 하지 못했다(노드가 사라졌거나 거절) */
    void failed(Act a, List<ScreenChat.Item> items, int w, int h) {
        if (done) return;
        if (Act.CLICK.equals(a.kind) && ("reveal".equals(a.text) || "confirm".equals(a.text))) note("‘" + ("reveal".equals(a.text) ? shortLabel(String.valueOf(diag.get("reveal"))) : shortLabel(String.valueOf(diag.get("confirm")))) + "’을(를) 누르지 못했어요");
        if (Act.SET_TEXT.equals(a.kind)) {
            failSend(items, w, h, "setTextFail");
        } else if (Act.CLICK.equals(a.kind) && "send".equals(a.text) && sending != null && sendTries == 1) {
            sendAt = 0;   // 보내기를 못 눌렀다: 다음 번에 바로 키보드의 보내기로(입력 칸에 글이 그대로 있으면)
        }
    }

    private void failSend(List<ScreenChat.Item> items, int w, int h, String how) {
        note("setTextFail".equals(how) ? "입력 칸에 글을 넣지 못해 상대 말만 적어요" : "보내기가 안 돼 상대 말만 적어요");
        diag.put("sendHow", how);
        diag.put("snap", ScreenChat.snapshot(items, w, h, 1500));
        if (sending != null) unsent(sending);
        sending = null;
        clickDue = 0;
        observer = true;
    }

    /** 끝날 때까지 대답하지 못한 말: 기록(요약)에는 남기고, 그 말에 지은 대답은 보내지 않았으니 기록에서 뺀다 */
    private void drainPending() {
        if (pending.isEmpty() || done) return;
        List<String> lines = new ArrayList<>(pending);
        pending.clear();
        for (String line : lines) {
            if (brain.isReaction(line)) {
                brain.noteHeard(line);
                continue;
            }
            CallBrain.Reply r = brain.heard(line);
            if (r != null && r.say != null && !r.say.trim().isEmpty()) brain.dropAi(r.say);
        }
    }

    /** 보내지 못한 대답은 기록에 그렇게 적는다(상대가 듣지 못한 말을 들은 것처럼 남기지 않게) */
    private void unsent(String text) {
        for (int i = brain.transcript.size() - 1; i >= 0; i--) {
            String[] x = brain.transcript.get(i);
            if ("ai".equals(x[0]) && x[1].equals(text)) {
                x[1] = "(전하지 못함) " + x[1];
                break;
            }
        }
        diag.put("unsent", (diag.get("unsent") instanceof Integer ? (Integer) diag.get("unsent") : 0) + 1);
    }

    private void end(List<Act> acts, String kind, String why) {
        drainPending();
        if (llmRules != null) {
            unsent(llmRules.say);
            llmRules = null;
            llmSeq = 0;
        }
        note("끝: " + why);
        done = true;
        diag.put("heard", heardCount);
        diag.put("sent", sentCount);
        if (!diag.containsKey("input")) diag.put("input", inputSeen ? "found" : "none");
        acts.add(new Act(kind, -1, 0, why));
    }

    /** 밖에서 끝났을 때(상대가 끊음 · 내가 멈춤): 기록용 숫자를 채운다 */
    void close() {
        drainPending();
        if (llmRules != null) {
            unsent(llmRules.say);
            llmRules = null;
            llmSeq = 0;
        }
        done = true;
        diag.put("heard", heardCount);
        diag.put("sent", sentCount);
        if (!diag.containsKey("input")) diag.put("input", inputSeen ? "found" : "none");
    }
}
EOF_SDRIVER
cat > "$A/app/src/main/java/com/pinpoint/radar/Gem.java" <<'EOF_GEM'
package com.pinpoint.radar;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

/**
 * 구글 Gemini로 하는 대화(내 Gemini API 키가 있을 때). 안드로이드와 상관없는 자바라서 노트북에서 시험한다.
 * 상대 말마다 지금까지의 통화 내용을 보여 주고 "이어서 할 말"을 JSON으로 받는다.
 * 대화 규칙(CallBrain)은 그대로 돌아가며 급함·광고·사기 표시와, Gemini가 늦거나 안 될 때 쓸 대답을 만든다.
 * 키가 틀리거나 인터넷이 안 되면 그 통화는 규칙으로만 대답한다. 하루 무료 한도가 다 차면 다른 모델로 넘어간다.
 */
final class Gem {
    // 앞에서부터 해 보고, 되는 모델을 기억한다(모델은 해마다 바뀌어서 여러 개를 둔다)
    static final String[] MODELS = {"gemini-2.5-flash", "gemini-2.5-flash-lite", "gemini-3.1-flash-lite", "gemini-3.5-flash"};
    static final String HOST = "https://generativelanguage.googleapis.com/v1beta/models/";

    /** 인터넷으로 보내기(시험에서는 가짜로 바꾼다) */
    interface Net {
        Resp post(String url, String key, String body, int timeoutMs) throws IOException;
    }

    static final class Resp {
        final int code;
        final String body;

        Resp(int code, String body) {
            this.code = code;
            this.body = body == null ? "" : body;
        }
    }

    /** Gemini의 대답 */
    static final class Answer {
        boolean ok, end, urgent, callback, spam, scam;
        String say = "", memo = "", model = "";
        String error = "";   // "" · key(키가 틀림) · quota(무료 한도) · net(인터넷) · blocked(안전 필터) · bad(이상한 대답) · busy(서버)
        String detail = "";  // 오류 글(진행 기록용, 짧게)
        long ms;

        /** 사람이 읽을 실패 까닭 */
        String why() {
            switch (error) {
                case "key": return "키가 맞지 않아요";
                case "quota": return "오늘 무료 사용량을 다 썼어요";
                case "net": return "인터넷 연결이 안 돼요";
                case "blocked": return "안전 필터에 걸렸어요";
                case "busy": return "Gemini 서버가 바빠요";
                case "bad": return "대답이 이상했어요";
                default: return error.isEmpty() ? "" : error;
            }
        }
    }

    /** 이 통화에 대해 Gemini에게 알려 줄 것 */
    static final class Ctx {
        String owner = "";       // 주인 이름("성진")
        String status = "";      // 지금 상황("회의 중")
        String caller = "";      // 연락처에 저장된 이름(없으면 "")
        String callAs = "";      // 상대를 부를 말("어머님", "병장님"). 없으면 ""
        String numberKind = "";  // "인터넷 전화(070)" 같은 번호의 성격. 없으면 ""
        String knownSpam = "";   // 전에 광고·사기로 기억한 번호면 그 까닭
        boolean repeat;          // 3분 안에 다시 건 전화
        boolean viaScreen = true;  // 삼성 통화 스크리닝으로 받은 통화(앞에 삼성 비서가 물었다)
        int hour = 12;
    }

    private static String ownerCall(Ctx c) {
        String o = c.owner == null ? "" : c.owner.trim().replaceAll("\\s*(씨|님)$", "");
        return o.isEmpty() ? "휴대폰 주인" : o + " 씨";
    }

    private static String hourText(int h) {
        int x = ((h % 24) + 24) % 24;
        if (x < 6) return "새벽 " + (x == 0 ? 12 : x) + "시쯤";
        if (x < 12) return "오전 " + x + "시쯤";
        if (x == 12) return "낮 12시쯤";
        if (x < 18) return "오후 " + (x - 12) + "시쯤";
        return "저녁 " + (x - 12) + "시쯤";
    }

    /** 누가 걸었나(Gemini에게 알려 줄 말) */
    static String callerText(Ctx c) {
        StringBuilder b = new StringBuilder();
        if (c.caller != null && !c.caller.trim().isEmpty()) {
            b.append("연락처에 '").append(c.caller.trim()).append("'(으)로 저장된 사람");
            if (c.callAs != null && !c.callAs.trim().isEmpty()) b.append(". 부를 때는 '").append(c.callAs.trim()).append("'(이)라고 불러");
        } else {
            b.append("연락처에 없는 번호");
            if (c.numberKind != null && !c.numberKind.trim().isEmpty()) b.append("(").append(c.numberKind.trim()).append(")");
        }
        if (c.knownSpam != null && !c.knownSpam.trim().isEmpty()) b.append(". 전에 '").append(c.knownSpam.trim()).append("'(으)로 기억해 둔 번호");
        if (c.repeat) b.append(". 방금 전에 걸었다가 다시 건 전화");
        return b.toString();
    }

    static String systemPrompt(Ctx c) {
        String o = ownerCall(c);
        String st = c.status == null ? "" : c.status.trim();
        String why = st.isEmpty() ? "지금 전화를 받을 수 없어서" : "지금 " + st + (st.endsWith("중") ? "이라서" : " 중이라서");
        StringBuilder b = new StringBuilder();
        b.append("너는 ").append(o).append("의 휴대폰에 걸려 온 전화를 대신 받은 AI 비서야. 사람 비서처럼 자연스럽게 통화하되, AI라는 건 숨기지 마.\n\n");
        b.append("[지금 상황]\n");
        b.append("- ").append(o).append("는 ").append(why).append(" 전화를 못 받아.\n");
        b.append("- 지금 시각: ").append(hourText(c.hour)).append("\n");
        b.append("- 건 사람: ").append(callerText(c)).append("\n");
        if (c.viaScreen) {
            b.append("- 처음엔 삼성 '통화 스크리닝' 비서가 받아서 이름이나 용건을 물었고, 지금부터는 네가 이어서 대답해. 네가 쓴 글은 음성으로 바뀌어 상대에게 들려. 삼성 비서가 이미 물은 걸 똑같이 또 묻지 마.\n");
        }
        b.append("- 상대 말은 음성 인식으로 받아 적은 글이라 틀린 글자나 띄어쓰기가 있을 수 있어. 소리가 비슷한 말을 떠올려 뜻으로 알아들어.\n\n");
        b.append("[말투]\n");
        b.append("- 전화로 말하듯 짧은 해요체 존댓말. 한 번에 한두 문장, 되도록 50자 안쪽.\n");
        b.append("- 소리로 읽히니까 이모지, 괄호, 따옴표, 별표, 목록, 영어 약어는 쓰지 마.\n");
        b.append("- 기계나 상담원 말투는 쓰지 마. 예: \"무엇을 도와드릴까요\", \"고객님\", \"말씀하신 내용\", \"확인되었습니다\", \"~하시겠습니까\", \"죄송하지만 저는 AI라서\".\n");
        b.append("- 상대 말을 그대로 따라 읽지 말고, 알아들었다는 걸 짧게 보여 줘. 예: \"아, 내일 세 시요?\", \"네, 택배요.\"\n");
        b.append("- 매번 같은 말로 시작하지 말고, 같은 말이나 같은 질문을 되풀이하지 마.\n");
        b.append("- 가족이나 친구가 반말을 해도 너는 부드러운 존댓말로 해.\n\n");
        b.append("[할 일]\n");
        b.append("- 아직 AI라고 밝히지 않았으면 이번 대답에서 자연스럽게 밝혀. 예: \"저는 ").append(o).append(" AI 비서예요.\" 이미 밝혔으면 다시 말하지 마. 사람이냐고 물으면 솔직하게 AI라고 해.\n");
        b.append("- 왜 대신 받았는지는 한 번만 짧게 말하고, 용건을 들어서 ").append(o).append("에게 전하겠다고 해.\n");
        b.append("- 꼭 필요할 때만 한 번씩 물어: 누구신지(모르는 번호일 때), 다시 연락받을 번호, 급한 일인지. 이미 들은 건 묻지 마.\n");
        b.append("- 상대가 이름이나 용건을 말하기 싫어하면 다그치지 말고 \"네, 괜찮아요\" 하고 넘어가.\n");
        b.append("- 언제 통화할 수 있냐고 물으면 정확한 시간은 모른다고 하고, 끝나는 대로 연락드리라고 하겠다고 해.\n\n");
        b.append("[하면 안 되는 것]\n");
        b.append("- ").append(o).append(" 대신 약속하거나 결정하거나 승낙하지 마(만날 약속, 돈, 계약, 부탁). \"전해 드릴게요\", \"확인하고 연락드리라고 할게요\"까지만.\n");
        b.append("- ").append(o).append("의 위치, 일정, 연락처, 개인정보나 다른 사람 정보는 알려 주지 마. 모르는 건 지어내지 마.\n");
        b.append("- 돈 보내기, 계좌, 카드, 인증번호, 앱 설치, 링크 얘기에는 응하지 말고 ").append(o).append("가 직접 확인할 거라고만 해.\n");
        b.append("- 검찰, 경찰, 금감원, 은행을 사칭하거나 돈이나 개인정보를 요구하는 사기 같으면 응하지 말고 짧게 끝내(scam과 end를 true로).\n");
        b.append("- 보험, 대출, 카드, 통신, 투자, 분양 같은 광고나 영업, 설문이면 짧고 정중하게 거절하고 끝내(spam과 end를 true로). 예: \"아, 괜찮아요. 앞으로 연락 안 주셔도 돼요. 수고하세요.\"\n\n");
        b.append("[끝내기]\n");
        b.append("- 용건을 다 들었고 상대가 인사하거나 더 할 말이 없으면 짧게 인사하고 end를 true로. 예: \"네, 그렇게 전해 드릴게요. 들어가세요.\"\n");
        b.append("- 같은 말만 되풀이되거나 알아들을 수 없는 말만 이어지면 정중히 인사하고 끝내.\n\n");
        b.append("[예시]\n");
        b.append("삼성 비서: 성함을 말씀해 주시겠어요? / 상대: 싫어. / 상대: 싫다니까.\n");
        b.append("→ say: \"네, 괜찮아요. 저는 ").append(o).append(" AI 비서예요. ").append(o).append("가 ").append(why).append(" 제가 대신 받았는데, 전하실 말씀 있으세요?\"\n");
        b.append("상대: 내일 저녁에 밥 먹을 수 있냐고 물어봐 줘.\n");
        b.append("→ say: \"아, 내일 저녁 식사요? 제가 일정은 몰라서요, 물어보고 연락드리라고 할게요.\"\n\n");
        b.append("[대답 형식] JSON 하나만 내놔.\n");
        b.append("- say: 상대에게 할 말\n");
        b.append("- end: 이 말을 하고 전화를 끊을지\n");
        b.append("- memo: 지금까지 들은 걸 ").append(o).append("에게 전할 한두 문장(누가, 무슨 일, 다시 연락이 필요한지와 번호, 급한지). 용건이 없으면 \"용건은 말하지 않았어요\"\n");
        b.append("- urgent: 급한 일인지 · callback: 연락해 달라는지 · spam: 광고나 영업인지 · scam: 사기가 의심되는지\n");
        return b.toString();
    }

    /**
     * 통화 내용 → Gemini에게 줄 글. talk의 한 줄은 {누구, 말}: 누구는 "상대" · "나" · "삼성 비서".
     * 길면 앞부분을 잘라 마지막 30줄만 보낸다
     */
    static String userPrompt(List<String[]> talk, boolean disclosed) {
        StringBuilder b = new StringBuilder("[통화 내용 · 위에서부터 순서대로]\n");
        int from = Math.max(0, talk.size() - 30);
        if (from > 0) b.append("(앞부분 생략)\n");
        int n = 0;
        for (int i = from; i < talk.size(); i++) {
            String[] x = talk.get(i);
            if (x == null || x.length < 2 || x[1] == null || x[1].trim().isEmpty()) continue;
            String t = x[1].replaceAll("\\s+", " ").trim();
            if (t.length() > 300) t = t.substring(0, 300) + "…";
            b.append(x[0]).append(": ").append(t).append("\n");
            n++;
        }
        if (n == 0) b.append("상대: 여보세요?\n");
        b.append("\nAI라고 밝혔나: ").append(disclosed ? "이미 밝힘(다시 말하지 마)" : "아직 안 밝힘(이번에 밝혀)").append("\n");
        b.append("위 통화에 이어서, 상대의 마지막 말에 할 대답을 JSON으로.");
        return b.toString();
    }

    private static boolean gen3(String model) { return model.startsWith("gemini-3"); }

    /** 요청 본문 */
    static String requestBody(String sys, String user, String model, boolean thinkCfg) {
        try {
            JSONObject body = new JSONObject();
            JSONObject si = new JSONObject();
            si.put("parts", new JSONArray().put(new JSONObject().put("text", sys)));
            body.put("systemInstruction", si);
            JSONObject msg = new JSONObject();
            msg.put("role", "user");
            msg.put("parts", new JSONArray().put(new JSONObject().put("text", user)));
            body.put("contents", new JSONArray().put(msg));
            JSONObject gc = new JSONObject();
            gc.put("temperature", 0.6);
            gc.put("maxOutputTokens", 600);
            gc.put("responseMimeType", "application/json");
            JSONObject props = new JSONObject();
            props.put("say", new JSONObject().put("type", "STRING"));
            props.put("end", new JSONObject().put("type", "BOOLEAN"));
            props.put("memo", new JSONObject().put("type", "STRING"));
            props.put("urgent", new JSONObject().put("type", "BOOLEAN"));
            props.put("callback", new JSONObject().put("type", "BOOLEAN"));
            props.put("spam", new JSONObject().put("type", "BOOLEAN"));
            props.put("scam", new JSONObject().put("type", "BOOLEAN"));
            JSONObject schema = new JSONObject();
            schema.put("type", "OBJECT");
            schema.put("properties", props);
            schema.put("required", new JSONArray().put("say").put("end").put("memo"));
            gc.put("responseSchema", schema);
            if (thinkCfg) {   // 생각하는 시간을 줄여 빨리 대답하게(모르는 모델이면 빼고 다시 보낸다)
                if (gen3(model)) gc.put("thinkingConfig", new JSONObject().put("thinkingLevel", "minimal"));
                else if (model.equals("gemini-2.5-flash")) gc.put("thinkingConfig", new JSONObject().put("thinkingBudget", 0));
            }
            body.put("generationConfig", gc);
            return body.toString();
        } catch (Exception e) {
            return "{}";
        }
    }

    private static boolean hasThink(String model) { return gen3(model) || model.equals("gemini-2.5-flash"); }

    /** 응답 본문 → 대답. 실패면 ok=false와 error */
    static Answer parse(String body) {
        Answer a = new Answer();
        String text;
        try {
            JSONObject o = new JSONObject(body);
            JSONArray cands = o.optJSONArray("candidates");
            if (cands == null || cands.length() == 0) {
                a.error = "blocked";
                JSONObject pf = o.optJSONObject("promptFeedback");
                a.detail = pf == null ? "대답 없음" : pf.optString("blockReason", "대답 없음");
                return a;
            }
            JSONObject c0 = cands.optJSONObject(0);
            JSONObject content = c0 == null ? null : c0.optJSONObject("content");
            JSONArray parts = content == null ? null : content.optJSONArray("parts");
            StringBuilder t = new StringBuilder();
            if (parts != null) {
                for (int i = 0; i < parts.length(); i++) {
                    JSONObject p = parts.optJSONObject(i);
                    if (p == null || p.optBoolean("thought", false)) continue;
                    t.append(p.optString("text", ""));
                }
            }
            text = t.toString().trim();
            if (text.isEmpty()) {
                a.error = "SAFETY".equals(c0 == null ? "" : c0.optString("finishReason")) ? "blocked" : "bad";
                a.detail = c0 == null ? "" : c0.optString("finishReason", "빈 대답");
                return a;
            }
        } catch (Exception e) {
            a.error = "bad";
            a.detail = "응답을 못 읽음";
            return a;
        }
        String js = text.replaceAll("^```(json)?", "").replaceAll("```$", "").trim();
        int i = js.indexOf('{'), j = js.lastIndexOf('}');
        try {
            if (i < 0 || j <= i) throw new IllegalStateException();
            JSONObject r = new JSONObject(js.substring(i, j + 1));
            a.say = cleanSay(r.optString("say", ""));
            a.end = r.optBoolean("end", false);
            a.memo = cleanMemo(r.optString("memo", ""));
            a.urgent = r.optBoolean("urgent", false);
            a.callback = r.optBoolean("callback", false);
            a.spam = r.optBoolean("spam", false);
            a.scam = r.optBoolean("scam", false);
        } catch (Exception e) {   // JSON이 아니다: 한두 문장짜리 글이면 그대로 말로 쓴다
            if (text.contains("{") || text.length() > 160) {
                a.error = "bad";
                a.detail = "JSON이 아님";
                return a;
            }
            a.say = cleanSay(text);
        }
        if (a.say.isEmpty()) {
            a.error = "bad";
            a.detail = "할 말이 비어 있음";
            return a;
        }
        a.ok = true;
        return a;
    }

    /** 소리로 읽기 좋게: 이모지·괄호·따옴표·별표를 빼고, 길면 문장 끝에서 자른다 */
    static String cleanSay(String s) {
        if (s == null) return "";
        String t = s.replaceAll("[\\r\\n\\t]+", " ")
            .replaceAll("[*_#`\"“”‘’\\[\\]{}<>()（）「」『』|]", " ")
            .replaceAll("[^\\p{IsHangul}\\p{IsLatin}\\p{N}\\s.,?!~'%:\\-·/]", " ")
            .replaceAll("\\s+([.,?!])", "$1")
            .replaceAll("\\s+", " ").trim();
        if (t.length() > 150) {
            int cut = -1;
            for (int k = 150; k >= 40; k--) {
                char ch = t.charAt(k - 1);
                if (ch == '.' || ch == '?' || ch == '!') { cut = k; break; }
            }
            t = (cut > 0 ? t.substring(0, cut) : t.substring(0, 150)).trim();
        }
        return t;
    }

    static String cleanMemo(String s) {
        if (s == null) return "";
        String t = s.replaceAll("[\\r\\n\\t]+", " ").replaceAll("[*_#`\\[\\]{}<>]", " ").replaceAll("\\s+", " ").trim();
        return t.length() > 220 ? t.substring(0, 219) + "…" : t;
    }

    /** 오류 응답 → 짧은 글(키는 절대 넣지 않는다) */
    private static String errMsg(String body) {
        try {
            JSONObject e = new JSONObject(body).optJSONObject("error");
            if (e != null) {
                String m = e.optString("status", "") + " " + e.optString("message", "");
                m = m.replaceAll("AIza[0-9A-Za-z_\\-]{10,}", "(키)").replaceAll("\\s+", " ").trim();
                return m.length() > 120 ? m.substring(0, 120) + "…" : m;
            }
        } catch (Exception x) { /* 무시 */ }
        String m = body.replaceAll("\\s+", " ").trim();
        return m.length() > 80 ? m.substring(0, 80) + "…" : m;
    }

    /**
     * 물어본다: prefer(지난번에 된 모델)부터, 안 되면 다음 모델로. 전체 시간이 timeoutMs를 넘지 않게.
     * 키가 틀리거나 인터넷이 안 되면 다른 모델을 해 보지 않는다
     */
    static Answer ask(Net net, String key, String prefer, Ctx c, List<String[]> talk, boolean disclosed, int timeoutMs) {
        long t0 = System.currentTimeMillis();
        if (key == null || key.trim().isEmpty()) {
            Answer a = new Answer();
            a.error = "key";
            a.detail = "키 없음";
            return a;
        }
        Answer last = null;
        List<String> order = new ArrayList<>();
        if (prefer != null && !prefer.isEmpty()) order.add(prefer);
        for (String m : MODELS) if (!order.contains(m)) order.add(m);
        String sys = systemPrompt(c), user = userPrompt(talk, disclosed);
        boolean quota = false;
        for (String model : order) {
            boolean think = hasThink(model);
            for (int round = 0; round < 2; round++) {
                int left = (int) (timeoutMs - (System.currentTimeMillis() - t0));
                if (left < 700) {   // 시간이 다 됐다: 앞에서 난 오류(없으면 시간 초과)를 돌려준다
                    Answer a = last != null ? last : new Answer();
                    if (last == null) {
                        a.error = "net";
                        a.detail = "시간 초과";
                    }
                    if (quota) a.error = "quota";
                    a.ms = System.currentTimeMillis() - t0;
                    return a;
                }
                Resp r;
                try {
                    r = net.post(HOST + model + ":generateContent", key.trim(), requestBody(sys, user, model, think), left);
                } catch (IOException e) {
                    Answer a = new Answer();
                    a.error = "net";
                    a.detail = e.getClass().getSimpleName();
                    a.model = model;
                    a.ms = System.currentTimeMillis() - t0;
                    return a;
                }
                if (r.code == 200) {
                    Answer a = parse(r.body);
                    a.model = model;
                    a.ms = System.currentTimeMillis() - t0;
                    if (a.ok || "blocked".equals(a.error)) return a;
                    last = a;
                    break;   // 이상한 대답: 다음 모델
                }
                String em = errMsg(r.body);
                Answer a = new Answer();
                a.model = model;
                a.detail = r.code + " " + em;
                a.ms = System.currentTimeMillis() - t0;
                if (r.code == 401 || r.code == 403 || (r.code == 400 && em.matches("(?is).*(api[ _]?key|API_KEY_INVALID|key not valid|permission).*"))) {
                    a.error = "key";
                    return a;
                }
                if (r.code == 400 && think && em.toLowerCase().contains("think")) {   // 이 모델은 생각 설정을 모른다: 빼고 한 번 더
                    think = false;
                    last = a;
                    a.error = "bad";
                    continue;
                }
                if (r.code == 429) {
                    quota = true;
                    a.error = "quota";
                } else if (r.code >= 500) {
                    a.error = "busy";
                } else {
                    a.error = "bad";
                }
                last = a;
                break;   // 다음 모델
            }
        }
        Answer a = last != null ? last : new Answer();
        if (last == null) a.error = "bad";
        if (quota) a.error = "quota";
        a.ms = System.currentTimeMillis() - t0;
        return a;
    }

    /** 진짜 인터넷으로 보내기 */
    static final Net HTTP = (url, key, body, timeoutMs) -> {
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        try {
            c.setRequestMethod("POST");
            c.setConnectTimeout(Math.max(1000, Math.min(timeoutMs, 4000)));
            c.setReadTimeout(Math.max(1000, timeoutMs));
            c.setDoOutput(true);
            c.setUseCaches(false);
            c.setRequestProperty("Content-Type", "application/json; charset=utf-8");
            c.setRequestProperty("x-goog-api-key", key);
            byte[] out = body.getBytes(StandardCharsets.UTF_8);
            c.setFixedLengthStreamingMode(out.length);
            try (OutputStream os = c.getOutputStream()) {
                os.write(out);
            }
            int code = c.getResponseCode();
            InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
            return new Resp(code, in == null ? "" : readAll(in));
        } finally {
            c.disconnect();
        }
    };

    private static String readAll(InputStream in) throws IOException {
        try (InputStream is = in) {
            ByteArrayOutputStream b = new ByteArrayOutputStream();
            byte[] buf = new byte[8192];
            int n;
            while ((n = is.read(buf)) > 0) {
                b.write(buf, 0, n);
                if (b.size() > 512 * 1024) break;
            }
            return new String(b.toByteArray(), StandardCharsets.UTF_8);
        }
    }

    /**
     * 키처럼 보이나: 띄어쓰기 없는 영문·숫자·기호 20~300자.
     * 2026년 5월 28일부터 AI 스튜디오는 'AQ.'로 시작하는 새 키(인증 키, 점이 들어 있다)를 만들고, 예전 키는 'AIza'로 시작한다
     */
    static boolean keyLooksOk(String k) {
        return k != null && k.trim().matches("[!-~]{20,300}");
    }

    /** 붙여 넣은 글에서 키만 골라낸다(앞뒤 설명 글 · 줄바꿈 · 보이지 않는 글자가 섞여도). 없으면 "" */
    static String pickKey(String raw) {
        if (raw == null) return "";
        String s = raw.replaceAll("[\\u200B-\\u200D\\uFEFF]", "");
        String best = "";
        for (String tok : s.split("[\\s\"'“”‘’<>(),]+")) {
            if (!keyLooksOk(tok)) continue;
            if (tok.startsWith("AQ.") || tok.startsWith("AIza")) return tok;
            if (tok.length() > best.length()) best = tok;
        }
        return best;
    }
}
EOF_GEM
cat > "$A/app/src/main/java/com/pinpoint/radar/Pitch.java" <<'EOF_PITCH'
package com.pinpoint.radar;

import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * 목소리 높이(기본 주파수 F0) 재기: 음성 엔진이 만든 소리 파일로 남성·여성 목소리를 가른다.
 * 엔진마다 목소리 이름(예: ko-kr-x-koc-local)만으로는 남녀를 알 수 없어서, 실제로 한 문장을 만들어 높이를 잰다.
 * 성인 남성 말소리는 대개 85~165Hz, 여성은 165~255Hz. 소리 있는 구간마다 자기상관으로 주기를 찾고 가운뎃값을 쓴다.
 */
final class Pitch {
    private Pitch() { }

    static final double MALE_MAX = 165, FEMALE_MIN = 175;

    /** 16비트 모노 PCM의 목소리 높이(Hz). 소리 있는 구간이 너무 적으면 0 */
    static double medianF0(short[] pcm, int rate) {
        if (pcm == null || rate < 8000 || pcm.length < rate / 4) return 0;
        // 약 8kHz로 줄인다(평균을 내며 솎아 내서 높은 소리가 접혀 들어오지 않게)
        int step = Math.max(1, (int) Math.round(rate / 8000.0));
        int fs = rate / step, n = pcm.length / step;
        double[] x = new double[n];
        for (int i = 0; i < n; i++) {
            double sum = 0;
            for (int k = 0; k < step; k++) sum += pcm[i * step + k];
            x[i] = sum / step;
        }
        int frame = (int) (fs * 0.045), hop = (int) (fs * 0.015);
        int minLag = Math.max(2, fs / 400), maxLag = Math.min(frame - 2, fs / 60);
        // 큰 소리 구간만(가장 큰 구간의 15% 넘게)
        List<double[]> frames = new ArrayList<>();
        double loudest = 0;
        for (int s = 0; s + frame <= n; s += hop) {
            double mean = 0;
            for (int i = 0; i < frame; i++) mean += x[s + i];
            mean /= frame;
            double[] f = new double[frame];
            double e = 0;
            for (int i = 0; i < frame; i++) {
                f[i] = x[s + i] - mean;
                e += f[i] * f[i];
            }
            double rms = Math.sqrt(e / frame);
            loudest = Math.max(loudest, rms);
            frames.add(new double[]{rms, s});
        }
        List<Double> f0s = new ArrayList<>();
        double[] r = new double[maxLag + 2];
        for (double[] fr : frames) {
            if (fr[0] < loudest * 0.15 || fr[0] < 30) continue;
            int s = (int) fr[1];
            double[] f = new double[frame];
            double mean = 0;
            for (int i = 0; i < frame; i++) mean += x[s + i];
            mean /= frame;
            for (int i = 0; i < frame; i++) f[i] = x[s + i] - mean;
            double best = 0;
            for (int lag = minLag; lag <= maxLag + 1 && lag < frame; lag++) {
                double num = 0, ea = 0, eb = 0;
                for (int i = 0; i + lag < frame; i++) {
                    num += f[i] * f[i + lag];
                    ea += f[i] * f[i];
                    eb += f[i + lag] * f[i + lag];
                }
                r[lag] = ea > 0 && eb > 0 ? num / Math.sqrt(ea * eb) : 0;
                if (lag <= maxLag) best = Math.max(best, r[lag]);
            }
            if (best < 0.55) continue;   // 소리 없는 구간 · 'ㅅ·ㅎ' 같은 바람 소리
            // 가장 높은 봉우리의 85% 넘는 봉우리 가운데 주기가 가장 짧은 것(한 옥타브 낮게 잡는 실수를 막는다)
            int pick = -1;
            for (int lag = minLag + 1; lag < maxLag; lag++) {
                if (r[lag] >= best * 0.85 && r[lag] >= r[lag - 1] && r[lag] >= r[lag + 1]) {
                    pick = lag;
                    break;
                }
            }
            if (pick < 0) continue;
            // 봉우리 꼭대기를 포물선으로 다듬는다
            double a = r[pick - 1], b = r[pick], c = r[pick + 1], den = a - 2 * b + c;
            double p = den == 0 ? 0 : 0.5 * (a - c) / den;
            double lag = pick + Math.max(-0.5, Math.min(0.5, p));
            double hz = fs / lag;
            if (hz >= 60 && hz <= 400) f0s.add(hz);
        }
        if (f0s.size() < 5) return 0;
        Collections.sort(f0s);
        return f0s.get(f0s.size() / 2);
    }

    /** "male" · "female" · "mid"(가운데쯤) · ""(잴 수 없음) */
    static String gender(double f0) {
        if (f0 <= 0) return "";
        if (f0 < MALE_MAX) return "male";
        if (f0 >= FEMALE_MIN) return "female";
        return "mid";
    }

    /** WAV 파일 바이트에서 16비트 PCM(여러 채널이면 첫 채널)과 표본율을 꺼낸다. 못 읽으면 null */
    static short[] wavPcm(byte[] wav, int[] rateOut) {
        if (wav == null || wav.length < 44 || !"RIFF".equals(ascii(wav, 0)) || !"WAVE".equals(ascii(wav, 8))) return null;
        int pos = 12, channels = 0, bits = 0, rate = 0, fmt = 0;
        while (pos + 8 <= wav.length) {
            String id = ascii(wav, pos);
            int size = le32(wav, pos + 4);
            int body = pos + 8;
            if (size < 0 || body + Math.min(size, wav.length - body) > wav.length) return null;
            if ("fmt ".equals(id) && size >= 16) {
                fmt = le16(wav, body);
                channels = le16(wav, body + 2);
                rate = le32(wav, body + 4);
                bits = le16(wav, body + 14);
            } else if ("data".equals(id)) {
                if (fmt != 1 || bits != 16 || channels < 1 || rate < 8000) return null;
                int len = Math.min(size, wav.length - body);
                int frames = len / (2 * channels);
                short[] out = new short[frames];
                for (int i = 0; i < frames; i++) out[i] = (short) le16(wav, body + i * 2 * channels);
                if (rateOut != null && rateOut.length > 0) rateOut[0] = rate;
                return out;
            }
            pos = body + size + (size & 1);
        }
        return null;
    }

    private static String ascii(byte[] b, int at) {
        return new String(b, at, 4, java.nio.charset.StandardCharsets.US_ASCII);
    }

    private static int le16(byte[] b, int at) {
        return (short) ((b[at] & 0xff) | (b[at + 1] << 8));
    }

    private static int le32(byte[] b, int at) {
        return (b[at] & 0xff) | ((b[at + 1] & 0xff) << 8) | ((b[at + 2] & 0xff) << 16) | (b[at + 3] << 24);
    }
}
EOF_PITCH
cat > "$A/app/src/main/java/com/pinpoint/radar/VoiceScan.java" <<'EOF_VOICESCAN'
package com.pinpoint.radar;

import android.content.Context;
import android.os.Bundle;
import android.speech.tts.TextToSpeech;
import android.speech.tts.UtteranceProgressListener;
import android.speech.tts.Voice;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

/**
 * 남자 목소리 찾기: 폰에 깔린 음성 엔진(기본 엔진 · 구글 · 삼성, 최대 3개)의 한국어 목소리마다
 * 한 문장을 소리 파일로 만들어 높이를 잰다(Pitch). 목소리 이름만으로는 남녀를 알 수 없기 때문이다.
 * 결과 {ok, voices:[{name, engine, engineLabel, local, quality, f0, gender}], defaultEngine, t}는 설정에 남겨 두고
 * 설정 화면이 목록에 '남성 · 여성'으로 보여 준다. 인터넷이 필요한 목소리는 재지 않는다(데이터·시간이 든다).
 */
final class VoiceScan {
    static final String GOOGLE = "com.google.android.tts", SAMSUNG = "com.samsung.SMT";
    static final String SAMPLE = "안녕하세요. 지금은 전화를 받기 어려워서 제가 대신 받았어요. 무슨 일로 전화하셨어요?";

    interface Done { void done(JSONObject result); }

    private static volatile boolean running;

    private VoiceScan() { }

    /** 다른 스레드에서 재고 끝나면 cb. 이미 재는 중이면 false */
    static boolean start(Context c, Done cb) {
        if (running) return false;
        running = true;
        final Context app = c.getApplicationContext();
        new Thread(() -> {
            JSONObject res = new JSONObject();
            JSONArray out = new JSONArray();
            try {
                String def = defaultEngine(app);
                AiCall.put(res, "defaultEngine", def);
                List<String> engines = new ArrayList<>();
                engines.add(def);
                for (String e : new String[]{GOOGLE, SAMSUNG}) if (!engines.contains(e) && installed(app, e)) engines.add(e);
                for (String e : engines) if (!e.isEmpty()) scanEngine(app, e, e.equals(def), out);
                AiCall.put(res, "ok", true);
            } catch (Exception e) {
                AiCall.put(res, "ok", false);
                AiCall.put(res, "error", e.getClass().getSimpleName());
            }
            AiCall.put(res, "voices", out);
            AiCall.put(res, "t", System.currentTimeMillis());
            AiCall.prefs(app).edit().putString("voiceScan", res.toString()).apply();
            running = false;
            cb.done(res);
        }, "voicescan").start();
        return true;
    }

    /** 지난번에 잰 결과(없으면 빈 것) */
    static JSONObject last(Context c) {
        try {
            return new JSONObject(AiCall.prefs(c).getString("voiceScan", "{}"));
        } catch (Exception e) {
            return new JSONObject();
        }
    }

    static String defaultEngine(Context c) {
        try {
            String s = android.provider.Settings.Secure.getString(c.getContentResolver(), "tts_default_synth");
            if (s != null && !s.trim().isEmpty()) return s.trim();
        } catch (Exception e) { /* 아래 */ }
        return installed(c, SAMSUNG) ? SAMSUNG : GOOGLE;
    }

    private static boolean installed(Context c, String pkg) {
        try {
            c.getPackageManager().getPackageInfo(pkg, 0);
            return true;
        } catch (Exception e) {
            return false;
        }
    }

    private static void scanEngine(Context app, String eng, boolean isDefault, JSONArray out) throws InterruptedException {
        final CountDownLatch init = new CountDownLatch(1);
        final int[] st = {TextToSpeech.ERROR};
        TextToSpeech tts;
        try {
            tts = new TextToSpeech(app, s -> {
                st[0] = s;
                init.countDown();
            }, eng);
        } catch (Exception e) {
            return;
        }
        try {
            if (!init.await(8, TimeUnit.SECONDS) || st[0] != TextToSpeech.SUCCESS) return;
            String label = eng;
            try {
                for (TextToSpeech.EngineInfo ei : tts.getEngines()) if (eng.equals(ei.name) && ei.label != null) label = ei.label;
            } catch (Exception e) { /* 이름만 */ }
            Set<Voice> vs = tts.getVoices();
            List<Voice> ko = new ArrayList<>();
            if (vs != null) for (Voice v : vs) {
                Locale l = v.getLocale();
                if (l != null && "ko".equals(l.getLanguage())) ko.add(v);
            }
            Collections.sort(ko, (a, b) -> a.isNetworkConnectionRequired() != b.isNetworkConnectionRequired()
                ? (a.isNetworkConnectionRequired() ? 1 : -1) : a.getName().compareTo(b.getName()));
            final Map<String, CountDownLatch> wait = new ConcurrentHashMap<>();
            tts.setOnUtteranceProgressListener(new UtteranceProgressListener() {
                @Override
                public void onStart(String id) { }

                @Override
                public void onDone(String id) { release(id); }

                @Override
                @SuppressWarnings("deprecation")
                public void onError(String id) { release(id); }

                @Override
                public void onError(String id, int code) { release(id); }

                private void release(String id) {
                    CountDownLatch l = wait.remove(id);
                    if (l != null) l.countDown();
                }
            });
            int i = 0;
            for (Voice v : ko) {
                if (i >= 8) break;
                JSONObject o = new JSONObject();
                AiCall.put(o, "name", v.getName());
                AiCall.put(o, "engine", isDefault ? "" : eng);   // 기본 엔진의 목소리는 엔진을 따로 적지 않는다
                AiCall.put(o, "engineLabel", label);
                AiCall.put(o, "local", !v.isNetworkConnectionRequired());
                AiCall.put(o, "quality", v.getQuality());
                double f0 = 0;
                if (!v.isNetworkConnectionRequired()) {
                    File f = new File(app.getCacheDir(), "voicescan-" + (i++) + ".wav");
                    if (f.exists() && !f.delete()) continue;
                    tts.setVoice(v);
                    tts.setPitch(1f);
                    tts.setSpeechRate(1f);
                    String id = "scan-" + eng + "-" + i;
                    CountDownLatch l = new CountDownLatch(1);
                    wait.put(id, l);
                    int r = tts.synthesizeToFile(SAMPLE, new Bundle(), f, id);
                    if (r == TextToSpeech.SUCCESS && l.await(12, TimeUnit.SECONDS) && f.isFile()) {
                        int[] rate = new int[1];
                        short[] pcm = Pitch.wavPcm(read(f, 4 * 1024 * 1024), rate);
                        if (pcm != null) f0 = Pitch.medianF0(pcm, rate[0]);
                    }
                    //noinspection ResultOfMethodCallIgnored
                    f.delete();
                }
                AiCall.put(o, "f0", Math.round(f0));
                AiCall.put(o, "gender", Pitch.gender(f0));
                out.put(o);
            }
        } finally {
            try { tts.shutdown(); } catch (Exception e) { /* 무시 */ }
        }
    }

    private static byte[] read(File f, int max) {
        try (InputStream in = new FileInputStream(f)) {
            int len = (int) Math.min(max, f.length());
            byte[] b = new byte[len];
            int off = 0;
            while (off < len) {
                int n = in.read(b, off, len - off);
                if (n < 0) break;
                off += n;
            }
            return off == len ? b : java.util.Arrays.copyOf(b, off);
        } catch (Exception e) {
            return null;
        }
    }
}
EOF_VOICESCAN
cat > "$A/app/src/main/java/com/pinpoint/radar/CallAssistService.java" <<'EOF_SERVICE'
package com.pinpoint.radar;

import android.Manifest;
import android.accessibilityservice.AccessibilityService;
import android.annotation.SuppressLint;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageManager;
import android.content.pm.ResolveInfo;
import android.content.pm.ServiceInfo;
import android.database.Cursor;
import android.graphics.Rect;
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
import android.os.IBinder;
import android.os.Looper;
import android.os.ParcelFileDescriptor;
import android.os.PowerManager;
import android.os.SystemClock;
import android.provider.ContactsContract;
import android.provider.Settings;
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
import java.util.ArrayDeque;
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
 * 많은 폰(갤럭시 포함)은 통화 중 자기 스피커 소리를 반향 제거로 지워서 상대가 AI 목소리를 못 듣는다. 그래서 받는 방법(route)이 셋이다:
 *   screen  삼성 '통화 스크리닝'이 받고 말한다(시스템 기능이라 목소리가 통화에 직접 들어간다). 이 앱은 그 화면의 글을 읽고 대답을 입력한다
 *   speaker 위 방식(폰 스피커 → 마이크). 상대가 "여보세요"만 되풀이하면 못 듣는 것으로 보고 끊으며, 두 통 이어지면 받지 않기로 바꾼다
 *   off     받지 않는다(스팸으로 기억한 번호 끊기 · 원링 기록만)
 */
public class CallAssistService extends AccessibilityService {
    static volatile CallAssistService instance;
    static final String ACTION_STOP = "com.pinpoint.radar.AICALL_STOP";
    static final String ACTION_SOON = "com.pinpoint.radar.AICALL_SOON";
    // CH_LIVE: 'AI가 통화 중' 알림(소리·진동 없음 — 전화벨이 멈추자마자 알림음이 울리면 거슬린다), CH_QUIET: 광고 전화 기록(소리 없음)
    private static final String CH = "aicall", CH_URGENT = "aicall_urgent", CH_LIVE = "aicall_live", CH_QUIET = "aicall_quiet";
    private static final int ACT_STOP = 1, ACT_SOON = 2;
    private static final int NOTI_LIVE = 7001, NOTI_DONE = 7002, NOTI_URGENT = 7003;
    private static final String[] ANSWER_WORDS = {"받기", "전화 받기", "통화 받기", "수락", "Answer", "Accept"};
    private static final String[] SPEAKER_WORDS = {"스피커", "스피커폰", "Speaker", "Speakerphone"};
    private static final String[] END_WORDS = {"통화 종료", "전화 끊기", "통화 끊기", "끊기", "종료", "End call", "Hang up"};
    private static final String[] REJECT_WORDS = {"거절", "통화 거절", "Decline", "Reject"};
    private static final int RATE = 16000;
    private static final int MAX_PCM = RATE * 2 * 120;   // 한 통화에 남길 상대 목소리(최대 2분)
    private static final byte[] END = new byte[0];

    Handler main;
    private TextToSpeech tts;
    private boolean ttsReady;
    private String ttsEngine = "";   // 지금 목소리 엔진("" 폰 기본)
    private int uttNo;
    private final Map<String, Runnable> ttsDone = new HashMap<>();
    private BroadcastReceiver phoneReceiver;
    private String lastState = TelephonyManager.EXTRA_STATE_IDLE;
    private String ringNumber, lastRingNumber;
    private long ringAt;                       // 벨이 울리기 시작한 때(원링 알아보기)
    private boolean spamChecked, spamHandled;   // 이번 벨에서 스팸 번호를 확인했나 · 스팸이라 받지 않기로 했나
    private boolean ruleChecked;                 // 이번 벨에서 '사람마다 다르게'를 번호로 확인했나
    private Runnable answerTask, answerCheck, pressCheckTask;
    private boolean ringInSessionPosted;       // 스크리닝 통화 중에 울린 벨을 볼 일을 예약했다
    private String ringInSessionNumber;        // 그 벨의 번호
    private boolean popupSeen;                 // 이번 벨이 작은 팝업으로 떠 있었다(통화 어시스트 단추가 없다)
    private long choiceClickAt;                // 고르는 창에서 항목을 누른 때
    private boolean reRingHeld;                // 방금 스크리닝한 전화가 다시 울린 것으로 보고 안 누르는 중(번호가 다르면 새 전화로 받는다)
    private boolean answering;
    private boolean screenAnswer;              // 이번에는 '통화 스크리닝' 단추를 눌러 받았다(이어지면 화면으로 대화한다)
    private Runnable joinWatch;                // 삼성이 스스로 스크리닝한 통화인지 지켜본다
    private int joinTries, joinHits;
    private String answeredBy = "";
    private Session session;
    private SelfTest selfTest;
    private MediaPlayer player;
    private int savedCallVol = -1, savedMusicVol = -1;
    private PowerManager.WakeLock wake;
    private long offhookAt;                    // 대신 받은 때(인사를 너무 일찍 하지 않게)
    private long screenClickAt, idleAt;                // 통화 스크리닝(통화 어시스트) 단추를 누른 때: 늦게 이어져도 이 앱이 시작한 것으로 본다
    private boolean joinMarkSeen;              // 이어서 대답할지 보는 동안 스크리닝 표시를 본 적 있나
    private long screenEndAt;                  // 통화 스크리닝으로 한 AI 통화가 끝난 때(곧바로 같은 전화가 울리면 삼성 비서가 나에게 연결하는 벨로 본다)
    private String screenEndNumber;            // 그 통화의 번호
    private int joinDead;                      // '끝남' 소식 뒤 이어받기를 볼 때 통화가 없다고 본 횟수
    private final java.util.concurrent.ExecutorService gemPool = java.util.concurrent.Executors.newCachedThreadPool();   // Gemini에 묻기(인터넷이라 메인 스레드 밖에서)
    private String joinWhy = "";               // 마지막으로 본 스크리닝 판단(바뀔 때만 진행 기록에)
    private final ArrayList<String> callTrace = new ArrayList<>();   // 이번 전화의 진행 기록(통화 기록에 붙인다)
    static volatile String fgsState = "";   // 포그라운드 서비스: "" 안 씀 · start 켜는 중 · ok 켜짐 · denied … 못 켬(점검 결과에 남긴다)

    // ---------- 진행 기록 ----------
    /** 진행 기록에 한 줄: 앱 화면의 '최근 진행 기록'과 이번 통화 기록에 남는다(안 될 때 어디서 멈췄는지 보려고) */
    void t(String msg) {
        try {
            String line = AiCall.trace(this, msg);
            if (callTrace.size() < 150) callTrace.add(line);
        } catch (Throwable e) { /* 기록을 못 해도 통화는 계속 */ }
    }

    private String versionName() {
        try {
            return getPackageManager().getPackageInfo(getPackageName(), 0).versionName;
        } catch (Exception e) {
            return "?";
        }
    }

    private boolean batteryFree() {
        try {
            PowerManager pm = (PowerManager) getSystemService(POWER_SERVICE);
            return pm != null && pm.isIgnoringBatteryOptimizations(getPackageName());
        } catch (Exception e) {
            return false;
        }
    }

    /** 화면이 켜졌나 · 잠겼나(진행 기록용: 잠긴 화면에서 글을 쓸 수 있는지 보려고) */
    private String screenState() {
        try {
            PowerManager pm = (PowerManager) getSystemService(POWER_SERVICE);
            android.app.KeyguardManager km = (android.app.KeyguardManager) getSystemService(KEYGUARD_SERVICE);
            return "화면 " + (pm != null && pm.isInteractive() ? "켜짐" : "꺼짐") + " · " + (km != null && km.isKeyguardLocked() ? "잠김" : "안 잠김");
        } catch (Exception e) {
            return "화면 상태 모름";
        }
    }

    /** 오류를 한 줄로: 종류 · 내용 · 이 앱 안에서 난 곳 */
    static String errText(Throwable e) {
        String where = "";
        for (StackTraceElement f : e.getStackTrace()) {
            if (f.getClassName().startsWith("com.pinpoint.radar")) {
                where = " @" + f.getClassName().replace("com.pinpoint.radar.", "") + "." + f.getMethodName() + ":" + f.getLineNumber();
                break;
            }
        }
        String m = e.getMessage();
        return e.getClass().getSimpleName() + (m == null ? "" : ": " + (m.length() > 80 ? m.substring(0, 80) : m)) + where;
    }

    // ---------- 서비스 생명 주기 ----------
    @Override
    protected void onServiceConnected() {
        super.onServiceConnected();
        main = new Handler(Looper.getMainLooper());   // instance보다 먼저(앱 화면이 instance를 보자마자 main을 쓴다)
        instance = this;
        makeChannels();
        makeTts(AiCall.settings(this).optString("engine", ""));
        phoneReceiver = new BroadcastReceiver() {
            @Override
            @SuppressWarnings("deprecation")
            public void onReceive(Context c, Intent i) {
                try {
                    onPhoneState(i.getStringExtra(TelephonyManager.EXTRA_STATE), i.getStringExtra(TelephonyManager.EXTRA_INCOMING_NUMBER));
                } catch (Throwable e) {   // 여기서 죽으면 접근성 서비스가 통째로 멈춘다: 기록만 하고 넘어간다
                    t("오류(전화 상태): " + errText(e));
                }
            }
        };
        IntentFilter f = new IntentFilter(TelephonyManager.ACTION_PHONE_STATE_CHANGED);
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(phoneReceiver, f, Context.RECEIVER_EXPORTED);
        else registerReceiver(phoneReceiver, f);
        setLive(null, "대기 중");
        t("접근성 서비스 연결됨 · 안드로이드 " + Build.VERSION.SDK_INT + " · 앱 " + versionName() + " · 배터리 최적화 " + (batteryFree() ? "빠짐" : "걸림(재워질 수 있음)"));
    }

    /**
     * 목소리 엔진을 (다시) 만든다. 고른 목소리가 기본이 아닌 엔진(예: 구글)에 있으면 그 엔진으로.
     * 그 엔진을 못 쓰면 기본 엔진으로 돌아간다
     */
    private void makeTts(String engine) {
        TextToSpeech old = tts;
        tts = null;
        ttsReady = false;
        if (old != null) {
            try { old.shutdown(); } catch (Exception e) { /* 무시 */ }
        }
        ttsEngine = engine == null ? "" : engine;
        final TextToSpeech[] box = new TextToSpeech[1];
        TextToSpeech.OnInitListener l = status -> {
            if (box[0] != tts) return;   // 그사이 다른 엔진으로 바뀌었다
            ttsReady = status == TextToSpeech.SUCCESS;
            if (!ttsReady) {
                if (!ttsEngine.isEmpty() && main != null) main.post(() -> makeTts(""));
                return;
            }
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
        };
        try {
            box[0] = ttsEngine.isEmpty() ? new TextToSpeech(this, l) : new TextToSpeech(this, l, ttsEngine);
        } catch (Exception e) {
            ttsEngine = "";
            box[0] = new TextToSpeech(this, l);
        }
        tts = box[0];
    }

    /** 앱 화면이 설정을 저장했다: 목소리 엔진이 바뀌었으면 다시 만든다(통화·연습 중이면 끝난 뒤에) */
    static void settingsChanged() {
        CallAssistService s = instance;
        if (s == null || s.main == null) return;
        s.main.post(() -> {
            String e = AiCall.settings(s).optString("engine", "");
            if (!e.equals(s.ttsEngine) && s.session == null && s.selfTest == null) s.makeTts(e);
        });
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
        t("접근성 서비스 꺼짐");
        instance = null;
        try { unregisterReceiver(phoneReceiver); } catch (Exception e) { /* 이미 해제됨 */ }
        cancelAnswer();
        if (session != null) session.finish("서비스 꺼짐");
        if (selfTest != null) selfTest.cancel();
        if (tts != null) tts.shutdown();
        fgsStop();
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

    /** 알림의 '곧 전화한다고 전하기' */
    static void soonAll() {
        CallAssistService s = instance;
        if (s != null) s.main.post(s::ownerSoon);
    }

    /** AI가 "방금 ○○ 씨가 메시지를 보내셨는데요, 조금 있다가 바로 전화드린대요."라고 전하고 인사한 뒤 끊는다 */
    void ownerSoon() {
        Session s = session;
        if (s == null || s.practice || s.stopped || s.ownerSoonPending) return;
        if (s.viaScreen) {
            if (s.drv == null || !s.drv.canOwnerSay()) return;
            s.drv.ownerSays(s.brain.ownerSoon(), SystemClock.elapsedRealtime());
        } else {
            s.ownerSoonPending = true;   // 상대 말이 끝나면 다음 대답 대신 이 말을 한다
        }
        AiCall.put(s.diag, "owner", "soon");
        notifyNow(NOTI_LIVE, CH_LIVE, "AI 비서가 통화 중이에요", "곧 전화한다고 전하고 끊을게요", true, ACT_STOP, null);
    }

    void stopByUser() {
        Session s = session;
        if (s != null) s.finish("직접 통화");
        if (selfTest != null) selfTest.cancel();
        if (s != null && s.viaScreen && !s.practice) main.postDelayed(this::takeOver, 200);
    }

    /** 통화 스크리닝 중에 'AI 멈추고 내가 통화'를 눌렀다: 통화 화면을 앞으로 가져와 '음성 통화로 전환'(받기)을 눌러 바로 통화하게 한다 */
    private void takeOver() {
        if (!TelephonyManager.EXTRA_STATE_OFFHOOK.equals(lastState)) return;
        showInCall();
        main.postDelayed(() -> {
            Snap sn = snap();
            ScreenChat.Item b = ScreenChat.findTakeOver(sn.items);
            if (b != null) clickSmall(sn.node(b.idx), sn);
        }, 600);
    }

    /** 알림의 'AI 멈추고 내가 통화' 버튼 */
    public static class StopReceiver extends BroadcastReceiver {
        @Override
        public void onReceive(Context c, Intent i) {
            if (ACTION_STOP.equals(i.getAction())) stopAll();
            else if (ACTION_SOON.equals(i.getAction())) soonAll();
        }
    }

    // ---------- 전화 상태 ----------
    private void onPhoneState(String state, String number) {
        if (state == null) return;
        if (TelephonyManager.EXTRA_STATE_RINGING.equals(state)) {
            Session cur = session;
            if (cur != null && cur.viaScreen && !cur.practice) {   // 스크리닝으로 통화하는 중에 벨: 삼성 비서가 나에게 연결하는 중(모의 벨)일 수 있다
                if (!TelephonyManager.EXTRA_STATE_RINGING.equals(lastState)) t("스크리닝 중에 벨이 울림(삼성 비서가 나에게 연결하는 중일 수 있어요) · 새 전화인지 화면으로 봐요");
                lastState = state;
                if (!ringInSessionPosted) {
                    ringInSessionPosted = true;
                    ringInSessionNumber = null;   // 앞 벨의 번호가 남지 않게
                    main.postDelayed(() -> ringInSession(cur, 1), 1500);
                }
                if (number != null && !number.trim().isEmpty()) ringInSessionNumber = number;
                return;
            }
            if (!TelephonyManager.EXTRA_STATE_RINGING.equals(lastState) && screenEndAt > 0 && SystemClock.elapsedRealtime() - screenEndAt < 45000
                && (number == null || number.trim().isEmpty() || sameNumber(number, screenEndNumber))) {
                // 방금 스크리닝한 전화가 다시 울린다: 삼성 비서가 나에게 연결하는 벨이다. 단추를 다시 누르면 삼성 안내가 처음부터 되풀이된다
                screenEndAt = 0;
                lastState = state;
                ringNumber = number != null && !number.trim().isEmpty() ? number : screenEndNumber;
                answering = false;
                screenAnswer = false;
                reRingHeld = true;
                t("방금 스크리닝한 전화가 다시 울려요(삼성 비서가 나에게 연결하는 벨로 봄) · AI는 다시 누르지 않아요");
                setLive(null, "삼성 비서가 연결하는 전화예요 · 받으면 바로 통화돼요");
                return;
            }
            boolean hadNumber = ringNumber != null && !ringNumber.trim().isEmpty();
            if (number != null && !number.isEmpty()) ringNumber = number;   // 번호는 두 번째 방송에만 올 때가 있다
            if (TelephonyManager.EXTRA_STATE_RINGING.equals(lastState)) {
                if (reRingHeld && number != null && !number.trim().isEmpty() && screenEndNumber != null && !screenEndNumber.trim().isEmpty() && !sameNumber(number, screenEndNumber)) {
                    reRingHeld = false;   // 번호 없이 먼저 온 소식만 보고 '다시 울림'으로 봤는데, 번호가 다르다: 다른 사람의 새 전화
                    t("번호가 앞 통화와 달라 새 전화로 받아요");
                    startRing();
                    return;
                }
                if (!hadNumber && ringNumber != null && !ringNumber.trim().isEmpty())
                    t("번호 받음 · " + (lookupName(ringNumber) != null ? "연락처에 있음" : "연락처에 없음"));
                applyRuleLate();
                checkRingSpam();
                return;
            }
            boolean busy = TelephonyManager.EXTRA_STATE_OFFHOOK.equals(lastState);   // 통화 중에 온 두 번째 전화는 건드리지 않는다
            if (busy) {   // '연결됨'이 남아 있어도 소리 모드가 벨 · 보통이면 통화 중이 아니다(끝남 소식을 놓쳤다): 새 전화로 받는다
                int m = audioMode();
                if (m == AudioManager.MODE_RINGTONE || m == AudioManager.MODE_NORMAL) {
                    busy = false;
                    t("앞 통화의 ‘연결됨’ 상태가 남아 있었지만 지금은 통화 중이 아니라 새 전화로 받아요");
                }
            }
            lastState = state;
            if (busy) {
                t("통화 중에 다른 전화가 옴 · 건드리지 않아요");
                return;
            }
            startRing();
            return;
        }
        String prev = lastState;
        lastState = state;
        ringInSessionPosted = false;
        reRingHeld = false;
        if (TelephonyManager.EXTRA_STATE_OFFHOOK.equals(state)) {
            cancelAnswer();
            boolean ourClick = screenClickAt > 0 && SystemClock.elapsedRealtime() - screenClickAt < 20000;   // 단추를 누르고 늦게 이어졌어도 이 앱이 시작한 것
            t("통화 연결됨 · 앞 상태 " + stateName(prev) + (answering ? " · AI가 받는 중이었음" : "") + (ourClick ? " · 스크리닝 단추를 누른 뒤" : "") + (session != null ? " · 이미 AI 통화 중" : ""));
            // 울림 → 끝 → 연결처럼 이상한 순서로 와도, 단추를 누른 직후(끝난 지 3초 안)면 이 앱이 시작한 스크리닝이다
            boolean oddOrder = ourClick && TelephonyManager.EXTRA_STATE_IDLE.equals(prev) && SystemClock.elapsedRealtime() - idleAt < 3000;
            if (((TelephonyManager.EXTRA_STATE_RINGING.equals(prev) && (answering || ourClick)) || oddOrder) && session == null) {
                boolean viaScreen = screenAnswer || ourClick;
                if ((ringNumber == null || ringNumber.trim().isEmpty()) && ourClick) ringNumber = lastRingNumber;   // 울림 → 끝 → 연결처럼 이상한 순서로 와도 번호는 그대로
                answering = false;
                screenAnswer = false;
                if (viaScreen) {
                    answeredBy = "screen";
                    startScreenSession(ringNumber);
                } else {
                    startCallSession();
                }
            } else if (TelephonyManager.EXTRA_STATE_RINGING.equals(prev) && session == null && !spamHandled) {
                watchJoin(ringNumber, false);   // 내가 받았거나, 삼성이 스스로(자동 통화 스크리닝) 받았다: 스크리닝 화면이 확실할 때만 AI가 이어서 대답한다
            } else if (session == null) {
                t("AI는 이어받지 않아요" + (spamHandled ? "(스팸으로 정리한 전화)" : TelephonyManager.EXTRA_STATE_IDLE.equals(prev) ? "(내가 건 전화로 봄)" : "(울리던 전화가 아님)"));
            }
            return;
        }
        if (TelephonyManager.EXTRA_STATE_IDLE.equals(state)) {
            long nowI = SystemClock.elapsedRealtime();
            boolean dup = TelephonyManager.EXTRA_STATE_IDLE.equals(prev);   // 같은 소식이 두 번 온다(번호가 든 것 · 없는 것)
            Session cur = session;
            if (cur != null && cur.viaScreen && !cur.practice) {
                // 삼성 통화 스크리닝은 통화를 '소리 처리' 상태로 바꾸는데, 다른 앱에는 이것을 '끝남'으로 알린다. 진짜 끝났는지는 screenTick이 본다
                if (!dup) t("통화 끝 소식(앞 상태 " + stateName(prev) + ") · AI가 스크리닝으로 통화 중이라 진짜 끝났는지 따로 봐요 · " + aliveText());
                if (TelephonyManager.EXTRA_STATE_OFFHOOK.equals(prev)) cur.idleAfterOffhook = true;
                idleAt = nowI;
                cancelAnswer();
                return;
            }
            boolean ourClick = screenClickAt > 0 && nowI - screenClickAt < 20000;
            if (!dup && TelephonyManager.EXTRA_STATE_RINGING.equals(prev) && session == null && (screenAnswer || ourClick) && !spamHandled) {
                // '통화 어시스트 → 통화 스크리닝'을 누른 뒤의 '끝남': 삼성이 통화를 받아 스크리닝을 시작한 것(소리 처리 상태). 통화가 이어지지 않으면 AI가 곧 알아채고 멈춘다
                t("통화 끝 소식이 왔지만 스크리닝 단추를 누른 뒤라 삼성 통화 스크리닝이 받은 것으로 봐요 · " + aliveText());
                idleAt = nowI;
                cancelAnswer();
                stopJoinWatch();
                answering = false;
                screenAnswer = false;
                answeredBy = "screen";
                if (ringNumber != null) lastRingNumber = ringNumber;
                startScreenSession(ringNumber);
                return;
            }
            t("통화 끝 · 앞 상태 " + stateName(prev) + (TelephonyManager.EXTRA_STATE_RINGING.equals(prev) ? "(받기 전에 끊김)" : ""));
            idleAt = nowI;
            if (TelephonyManager.EXTRA_STATE_OFFHOOK.equals(prev)) screenClickAt = 0;   // 통화가 끝났다: 다음 연결(내가 거는 전화)은 이 앱과 상관없다
            cancelAnswer();
            stopJoinWatch();
            if (TelephonyManager.EXTRA_STATE_RINGING.equals(prev) && session == null && !answering && !spamHandled) {
                // 울리다 '끝남': 상대가 끊었거나, 삼성이 스스로 스크리닝을 시작했다(자동 통화 스크리닝도 '끝남'으로 알린다). 0.8초 뒤 통화가 살아 있나 본다
                final String num = ringNumber;
                final long ra = ringAt;
                main.postDelayed(() -> {
                    try { afterRingIdle(num, ra); } catch (Throwable e) { t("오류(끝남 뒤 확인): " + errText(e)); }
                }, 800);
            }
            answering = false;
            screenAnswer = false;
            if (session != null && !session.practice) session.finish("통화가 끊김");
            if (ringNumber != null && !ringNumber.trim().isEmpty()) AiCall.noteRing(this, ringNumber);   // 3분 안에 또 걸면 '다시 건 전화'
            if (ringNumber != null) lastRingNumber = ringNumber;
            ringNumber = null;
        }
    }

    private static String stateName(String st) {
        return TelephonyManager.EXTRA_STATE_RINGING.equals(st) ? "울림" : TelephonyManager.EXTRA_STATE_OFFHOOK.equals(st) ? "통화 중" : TelephonyManager.EXTRA_STATE_IDLE.equals(st) ? "대기" : String.valueOf(st);
    }

    /** 소리 모드(-1: 못 읽음). 4 = 통화 스크리닝(MODE_CALL_SCREENING, 안드로이드 11+) */
    private int audioMode() {
        try {
            AudioManager am = (AudioManager) getSystemService(AUDIO_SERVICE);
            return am == null ? -1 : am.getMode();
        } catch (Exception e) {
            return -1;
        }
    }

    /** 폰에 진행 중인 통화가 있나(TelecomManager.isInCall). 못 읽으면 null */
    @SuppressLint("MissingPermission")
    private Boolean telecomInCall() {
        try {
            TelecomManager tm = (TelecomManager) getSystemService(Context.TELECOM_SERVICE);
            if (tm != null && checkSelfPermission(Manifest.permission.READ_PHONE_STATE) == PackageManager.PERMISSION_GRANTED) return tm.isInCall();
        } catch (Exception e) { /* 못 읽음 */ }
        return null;
    }

    /**
     * 통화가 아직 살아 있나. 삼성 통화 스크리닝 중(소리 처리 상태)에는 전화 상태 방송이 '끝남(IDLE)'이라 방송만으로는 알 수 없다:
     * 통화 중 표시(isInCall)나 소리 모드(통화 · 앱 통화 · 스크리닝 · 벨)로 본다
     */
    private boolean callAlive() {
        int m = audioMode();
        return Boolean.TRUE.equals(telecomInCall()) || m == AudioManager.MODE_IN_CALL || m == AudioManager.MODE_IN_COMMUNICATION || m == 4 || m == AudioManager.MODE_RINGTONE;
    }

    private String aliveText() {
        Boolean ic = telecomInCall();
        int m = audioMode();
        String mn = m == 0 ? "보통" : m == 1 ? "벨" : m == 2 ? "통화" : m == 3 ? "앱 통화" : m == 4 ? "스크리닝" : m < 0 ? "?" : String.valueOf(m);
        return "통화 중 표시 " + (ic == null ? "?" : ic ? "예" : "아니요") + " · 소리 모드 " + mn;
    }

    /** 같은 번호인가(뒤 8자리 숫자로) */
    static boolean sameNumber(String a, String b) {
        if (a == null || b == null) return false;
        String x = a.replaceAll("[^0-9]", ""), y = b.replaceAll("[^0-9]", "");
        if (x.length() < 4 || y.length() < 4) return false;
        String tx = x.length() > 8 ? x.substring(x.length() - 8) : x, ty = y.length() > 8 ? y.substring(y.length() - 8) : y;
        return tx.equals(ty);
    }

    /** 새로 울리는 전화를 맡는다: 기다렸다가 통화 스크리닝 단추를 누를 준비 */
    private void startRing() {
        callTrace.clear();
        cancelAnswer();
        screenClickAt = 0;
        answering = false;
        screenAnswer = false;
        popupSeen = false;
        choiceClickAt = 0;
        reRingHeld = false;
        t("벨 울림 · 번호 " + (ringNumber != null && !ringNumber.trim().isEmpty() ? (lookupName(ringNumber) != null ? "있음(연락처)" : "있음(연락처에 없음)") : "아직 없음") + " · " + screenState());
        ringAt = SystemClock.elapsedRealtime();
        spamChecked = spamHandled = ruleChecked = false;
        if (session != null && session.practice) session.finish("전화가 와서 연습을 멈춤");
        if (selfTest != null) selfTest.cancel();
        onRingStart();
        checkRingSpam();
    }

    /**
     * 스크리닝으로 통화하는 중에 벨이 울렸다. 보통은 삼성 비서가 나에게 연결하는 벨이라 그대로 둔다.
     * 그런데 앞 통화가 이미 끊겼거나(살아 있는지 본 결과), 폰이 통화 상태를 안 알려 주는데 화면에 새 전화(통화 어시스트 단추)가 보이면
     * 앞 AI 통화를 정리하고 새 전화로 받는다(그대로 두면 새 전화를 AI가 받지 않는다)
     */
    private void ringInSession(Session cur, int attempt) {
        if (session != cur || cur.stopped || !TelephonyManager.EXTRA_STATE_RINGING.equals(lastState)) return;
        boolean fresh = false;
        try {
            List<ScreenChat.Item> items = snap().items;
            ScreenChat.Item b = ScreenChat.findScreenButton(items);
            fresh = b != null && ScreenChat.isAssist(b) && !ScreenChat.screeningSign(items);
        } catch (Throwable e) { /* 화면을 못 읽음 */ }
        boolean stale = cur.deadTicks > 0 || (fresh && !Boolean.TRUE.equals(cur.aliveAtStart));
        if (!stale) {
            if (attempt < 3) main.postDelayed(() -> ringInSession(cur, attempt + 1), 2000);
            else t("스크리닝 중 벨: 삼성 비서가 나에게 연결하는 벨로 봐요 · AI는 계속 들어요");
            return;
        }
        t("스크리닝 중 벨인데 " + (cur.deadTicks > 0 ? "앞 통화는 끊겼어요" : "새 전화 화면(통화 어시스트 단추)이 보여요") + " → 앞 AI 통화를 정리하고 새 전화로 받아요");
        cur.finish("다음 전화가 와서 정리");
        screenEndAt = 0;
        if (ringInSessionNumber != null && !ringInSessionNumber.trim().isEmpty()) ringNumber = ringInSessionNumber;
        ringInSessionNumber = null;
        lastState = TelephonyManager.EXTRA_STATE_RINGING;
        startRing();
    }

    private void onRingStart() {
        JSONObject set = AiCall.settings(this);
        String how = set.optString("route", "speaker");
        t("설정 · AI " + (set.optBoolean("on", false) ? "켜짐" : "꺼짐") + " · 받는 방법 " + how + " · 기다림 " + set.optInt("wait", 10) + "초 · 받을 전화 " + set.optString("who", "all")
            + " · 이어서 대답 " + (set.optBoolean("joinAuto", true) ? "켜짐" : "꺼짐") + (session != null ? " · AI가 이미 통화 중" : ""));
        if (!set.optBoolean("on", false) || session != null) return;
        if ("off".equals(how)) {   // 받지 않기: 스팸으로 기억한 번호 끊기·원링 기록만 한다
            setLive(null, "전화가 와요 · AI는 받지 않아요(받는 방법: 받지 않기)");
            return;
        }
        int wait = set.optInt("wait", 10);
        ruleChecked = ringNumber != null && !ringNumber.trim().isEmpty();   // 번호가 아직 없으면 두 번째 방송에서 다시 본다(applyRuleLate)
        JSONObject rule = ruleChecked ? ruleNow(set, ringNumber) : null;
        if (decides(rule)) {
            if (!"ai".equals(rule.optString("act"))) {
                t("사람마다 다르게: AI가 받지 않는 사람");
                setLive(null, whyNot(set, ringNumber));
                return;
            }
            wait = rule.optInt("wait", 3);
            t("사람마다 다르게: " + wait + "초 뒤 AI가 받는 사람");
        }
        t(wait + "초 뒤 " + ("screen".equals(how) ? "통화 스크리닝 단추를 누를게요" : "AI가 받을게요") + (ruleChecked ? "" : " (번호가 오면 사람마다 다르게를 다시 봄)"));
        setLive(null, "전화가 와요 · " + wait + "초 안에 안 받으면 " + ("screen".equals(how) ? "삼성 통화 스크리닝으로 " : "") + "AI가 받아요");
        answerTask = "screen".equals(how) ? this::tryScreen : this::tryAnswer;
        main.postDelayed(answerTask, wait * 1000L);
    }

    /** 번호가 두 번째 방송에 늦게 왔다: 사람마다 정한 대로 기다리는 시간을 다시 맞추거나, AI가 받지 않게 한다 */
    private void applyRuleLate() {
        if (ruleChecked || ringNumber == null || ringNumber.trim().isEmpty() || session != null || answering) return;
        ruleChecked = true;
        JSONObject set = AiCall.settings(this);
        String how = set.optString("route", "speaker");
        if (!set.optBoolean("on", false) || "off".equals(how)) return;
        JSONObject rule = ruleNow(set, ringNumber);
        if (!decides(rule)) return;
        cancelAnswer();
        if (!"ai".equals(rule.optString("act"))) {
            t("사람마다 다르게(번호가 늦게 옴): AI가 받지 않는 사람 · 예약 취소");
            setLive(null, whyNot(set, ringNumber));
            return;
        }
        int wait = rule.optInt("wait", 3);
        long left = Math.max(300, ringAt + wait * 1000L - SystemClock.elapsedRealtime());
        t("사람마다 다르게(번호가 늦게 옴): " + wait + "초 뒤로 다시 예약(" + (left / 100) / 10.0 + "초 남음)");
        answerTask = "screen".equals(how) ? this::tryScreen : this::tryAnswer;
        main.postDelayed(answerTask, left);
        setLive(null, "전화가 와요 · " + wait + "초 안에 안 받으면 " + ("screen".equals(how) ? "삼성 통화 스크리닝으로 " : "") + "AI가 받아요");
    }

    /** 앱의 '사람마다 다르게'에서 이 번호(연락처)에 정한 것. 없으면 null */
    private JSONObject ruleNow(JSONObject set, String number) {
        if (number == null || number.trim().isEmpty()) return null;
        return AiCall.ruleFor(set, number, lookupName(number), lookupContactId(number));
    }

    /** AI가 이 전화를 받을까: 사람마다 정한 것이 먼저, 없으면 'AI가 받을 전화'(모든 전화 · 연락처만 · 모르는 번호만) */
    private boolean aiTakes(JSONObject set, String number, String name) {
        JSONObject r = ruleNow(set, number);
        if (decides(r)) return "ai".equals(r.optString("act"));
        String who = set.optString("who", "all");
        return !(("contacts".equals(who) && name == null) || ("unknown".equals(who) && name != null));
    }

    /** 받을지·언제 받을지를 정한 규칙인가('받는 방법대로'는 부르는 말만 정한다) */
    private static boolean decides(JSONObject r) {
        return r != null && !"base".equals(r.optString("act"));
    }

    private String whyNot(JSONObject set, String number) {
        JSONObject r = ruleNow(set, number);
        if (r != null && "off".equals(r.optString("act")))
            return "전화가 와요 · " + (r.optString("name").isEmpty() ? "이 사람" : r.optString("name")) + " 전화는 AI가 받지 않아요(사람마다 다르게)";
        return "이 전화는 AI가 받지 않아요(받을 전화 설정)";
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
        t("스팸으로 기억한 번호(" + e.why + ") · " + ("reject".equals(act) ? "끊기" : "울리게 두기"));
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
    private void noteShortRing(String n, long ra) {
        long d = SystemClock.elapsedRealtime() - ra;
        if (n == null || n.trim().isEmpty() || ra == 0 || d > 4800) return;   // '끝남'을 0.8초 뒤에 보므로 그만큼 넉넉히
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
        if (pressCheckTask != null) main.removeCallbacks(pressCheckTask);
        answerTask = answerCheck = pressCheckTask = null;
    }

    private void tryAnswer() {
        answerTask = null;
        if (!TelephonyManager.EXTRA_STATE_RINGING.equals(lastState) || session != null || spamHandled) return;   // 그사이 받았거나 끊겼다(또는 스팸이라 두기로 했다)
        if (selfTest != null) selfTest.cancel();
        JSONObject set = AiCall.settings(this);
        String name = lookupName(ringNumber);
        if (!aiTakes(set, ringNumber, name)) {
            setLive(null, whyNot(set, ringNumber));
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

    /**
     * 받는 방법이 '삼성 통화 스크리닝'일 때: 울리는 전화 화면의 '통화 스크리닝'(또는 '텍스트 통화') 단추를 누른다.
     * 삼성이 받아 상대에게 인사하고, 상대 말을 글로 보여 준다. 이어지면(OFFHOOK) startScreenSession이 그 화면으로 대화한다.
     * 단추가 안 보이면(헤드업 알림으로만 울림) 통화 화면을 앞으로 가져와 다시 찾는다. 끝내 없으면 받지 않고 울리게 둔다
     * (이 폰에서 스피커로 받으면 상대가 AI 목소리를 못 듣는다)
     */
    private void tryScreen() {
        answerTask = null;
        if (!TelephonyManager.EXTRA_STATE_RINGING.equals(lastState) || session != null || spamHandled) {
            t("기다린 시간이 지났지만 안 누름 · 지금 " + stateName(lastState) + (session != null ? " · AI 통화 중" : "") + (spamHandled ? " · 스팸 정리" : ""));
            return;
        }
        if (selfTest != null) selfTest.cancel();
        JSONObject set = AiCall.settings(this);
        String name = lookupName(ringNumber);
        if (!aiTakes(set, ringNumber, name)) {
            t("AI가 받지 않음: " + whyNot(set, ringNumber));
            setLive(null, whyNot(set, ringNumber));
            return;
        }
        t("기다린 시간이 지남 → 통화 스크리닝 단추 찾기");
        try {
            screenClickTry(1);
        } catch (Throwable e) {
            t("오류(단추 누르기): " + errText(e));
        }
    }

    private void screenClickTry(int n) {
        if (!TelephonyManager.EXTRA_STATE_RINGING.equals(lastState) || session != null || answering) {
            t("단추 찾기 그만 · 지금 " + stateName(lastState) + (answering ? " · 이미 누름" : ""));
            return;
        }
        Snap sn = snap();
        ScreenChat.Item btn = ScreenChat.findScreenButton(sn.items);
        boolean clicked = false, tapped = false;
        if (btn != null) {
            clicked = clickSmall(sn.node(btn.idx), sn);
            if (!clicked) {   // 접근성 누르기를 받지 않는 단추: 손가락처럼 그 자리를 누른다
                tapped = tapNode(sn.node(btn.idx));
                clicked = tapped;
            }
            if (!clicked) t("‘" + btn.label() + "’ 단추는 찾았는데 누르지 못함(" + n + "번째)");
        }
        if (clicked) {
            pressed(btn, tapped, 1);
            return;
        }
        ScreenChat.Item pop = btn == null ? ScreenChat.popupTapTarget(sn.items, sn.w, sn.h) : null;
        if (pop != null) popupSeen = true;
        if (btn == null) t("통화 스크리닝 단추 없음(" + n + "번째)" + (pop != null ? " · 작은 팝업으로 떠 있어요" : "") + " · 보이는 앱: " + appsOf(sn));
        if (n == 1 || n == 5 || n == 9) {
            showInCall();   // 헤드업 알림으로만 떠 있으면 단추가 없다: 전화 화면을 앞으로
            t("전화 화면을 앞으로 가져옴");
        }
        if (pop != null && (n == 2 || n == 6 || n == 10)) {   // 폰을 쓰는 중이라 작은 팝업: 이름 줄을 눌러 전체 화면으로 연다(받기·거절 위는 안 누름)
            boolean ok = tapNode(sn.node(pop.idx));
            t(ok ? "팝업의 이름 줄을 눌러 전체 화면으로 열어 봤어요" : "팝업을 누르지 못했어요");
        }
        if (n < 12) {
            main.postDelayed(() -> {
                try { screenClickTry(n + 1); } catch (Throwable e) { t("오류(단추 누르기): " + errText(e)); }
            }, 700);
            return;
        }
        failedRecord(lookupName(ringNumber), popupSeen
            ? "받지 않음: 폰을 쓰는 중이라 전화가 화면 위 작은 팝업으로 떠서 ‘통화 어시스트’ 단추가 없었어요. 전화 앱 → ⋮ → 설정 → ‘앱 사용 중 수신 전화 화면’을 ‘전체 화면’으로 바꾸면 늘 받아요"
            : "받지 않음: 전화 화면에서 ‘통화 어시스트’나 ‘통화 스크리닝’ 단추를 찾지 못했어요. 전화 앱 → ⋮ → 설정 → 통화 스크리닝이 켜져 있는지 보세요", sn);
    }

    /** 스크리닝 단추를 눌렀다: 고르는 창을 보고, 그대로 울리면 다시 누르고, 10초 안에 이어지지 않으면 실패로 남긴다 */
    private void pressed(ScreenChat.Item btn, boolean tapped, int attempt) {
        answering = true;
        screenAnswer = true;
        answeredBy = "screen";
        screenClickAt = SystemClock.elapsedRealtime();
        boolean assist = ScreenChat.isAssist(btn);   // '통화 어시스트': 바로 시작되거나 고르는 창이 뜬다
        t("‘" + btn.label() + "’ " + (tapped ? "화면을 직접 눌렀어요" : "누름") + (attempt > 1 ? "(" + attempt + "번째)" : "") + (assist ? " → 고르는 창이 뜨면 고를게요" : ""));
        if (assist) main.postDelayed(() -> screenChoiceTry(1), 700);
        if (answerCheck != null) main.removeCallbacks(answerCheck);
        answerCheck = () -> {   // 통화가 이어지지 않으면 실패로 남긴다(그때 화면을 남겨 고르는 창의 이름도 알 수 있게)
            answerCheck = null;
            if (answering && TelephonyManager.EXTRA_STATE_RINGING.equals(lastState)) {
                answering = false;
                screenAnswer = false;
                t("누른 뒤 " + (assist ? 10 : 5) + "초가 지나도 통화가 이어지지 않음");
                failedRecord(lookupName(ringNumber), "‘" + btn.label() + "’ 단추를 " + attempt + "번 눌렀는데 통화 스크리닝이 시작되지 않았어요", snap());
            }
        };
        main.postDelayed(answerCheck, assist ? 10000 : 5000);
        if (pressCheckTask != null) main.removeCallbacks(pressCheckTask);
        pressCheckTask = () -> pressCheck(attempt);
        main.postDelayed(pressCheckTask, assist ? 3500 : 2500);
    }

    /** 누른 뒤에도 그대로 울리고 단추도 그대로다: 누르기를 말없이 무시하는 단추라 번갈아(화면 직접 · 접근성) 다시 누른다. 세 번까지 */
    private void pressCheck(int attempt) {
        pressCheckTask = null;
        if (!answering || !screenAnswer || session != null || !TelephonyManager.EXTRA_STATE_RINGING.equals(lastState)) return;   // 이어졌거나 끊겼다
        try {
            Snap s2 = snap();
            if (audioMode() == 4 || ScreenChat.screeningSign(s2.items)) return;   // 스크리닝은 시작됐다(소식만 늦다)
            ScreenChat.Item ch = ScreenChat.findScreenChoice(s2.items);
            if (ch != null) {   // 고르는 창이 떠 있다: 이미 고른 지 1.5초가 지났는데 그대로면 화면을 직접 누른다
                if (choiceClickAt > 0 && SystemClock.elapsedRealtime() - choiceClickAt > 1500 && attempt < 3) {
                    boolean ok = tapNode(s2.node(ch.idx));
                    t("고르는 창이 그대로라 ‘" + ch.label() + "’을(를) 화면에서 직접 " + (ok ? "눌렀어요" : "누르지 못했어요"));
                    choiceClickAt = SystemClock.elapsedRealtime();
                }
                if (attempt < 3) {
                    pressCheckTask = () -> pressCheck(attempt + 1);
                    main.postDelayed(pressCheckTask, 2500);
                }
                return;
            }
            if (attempt >= 3) return;   // 실패 기록은 answerCheck가 남긴다
            ScreenChat.Item b2 = ScreenChat.findScreenButton(s2.items);
            if (b2 == null) return;   // 단추가 사라졌다: 무언가 열렸다
            boolean tap = attempt % 2 == 1;
            boolean ok = tap ? tapNode(s2.node(b2.idx)) : clickSmall(s2.node(b2.idx), s2);
            if (!ok) {
                t("눌렀는데 그대로라 다시 누르려 했지만 못 눌렀어요");
                return;
            }
            t("‘" + b2.label() + "’을(를) 눌렀는데 그대로 울려서 다시 눌렀어요");
            pressed(b2, tap, attempt + 1);
        } catch (Throwable e) {
            t("오류(다시 누르기): " + errText(e));
        }
    }

    /** 화면에 보이는 앱들(진행 기록용, 짧게) */
    private static String appsOf(Snap sn) {
        java.util.LinkedHashSet<String> pk = new java.util.LinkedHashSet<>();
        for (ScreenChat.Item it : sn.items) if (!it.pkg.isEmpty()) pk.add(it.pkg.replace("com.samsung.android.", "삼성.").replace("com.android.", "안드로이드.").replace("com.google.android.", "구글."));
        String j = String.join(", ", pk);
        return j.isEmpty() ? "없음(화면을 못 읽음)" : (j.length() > 90 ? j.substring(0, 90) + "…" : j);
    }

    /** '통화 어시스트'를 누른 뒤 고르는 창이 뜨면 '텍스트 통화'(없으면 '통화 스크리닝')를 고른다. 바로 시작됐으면(전화가 이어짐) 할 일 없음 */
    private void screenChoiceTry(int n) {
        if (!answering || !screenAnswer || session != null || !TelephonyManager.EXTRA_STATE_RINGING.equals(lastState)) return;
        try {
            Snap sn = snap();
            ScreenChat.Item c = ScreenChat.findScreenChoice(sn.items);
            boolean byTap = false;
            boolean ok = c != null && clickRow(sn.node(c.idx), sn);
            if (c != null && !ok && n >= 2) ok = byTap = tapNode(sn.node(c.idx));   // 접근성 누르기를 안 받으면 화면을 직접
            if (ok) {
                choiceClickAt = SystemClock.elapsedRealtime();
                t("고르는 창에서 ‘" + c.label() + "’ 고름" + (byTap ? "(화면을 직접 눌렀어요)" : ""));
                return;
            }
            if (c != null && n == 1) t("고르는 창의 ‘" + c.label() + "’을(를) 누르지 못함");
            if (n >= 7) t("고르는 창이 안 보임(바로 시작되는 화면으로 봄)");
        } catch (Throwable e) {
            t("오류(고르는 창): " + errText(e));
        }
        if (n < 7) main.postDelayed(() -> screenChoiceTry(n + 1), 700);
    }

    /** 고르는 창의 한 줄을 누른다: 줄은 화면 너비만큼 넓을 수 있어 너비는 보지 않고, 높이가 화면의 15%를 넘는 큰 틀은 안 누른다 */
    private static boolean clickRow(AccessibilityNodeInfo n, Snap sn) {
        AccessibilityNodeInfo c = n;
        Rect r = new Rect();
        try {
            for (int up = 0; c != null && up <= 3; up++, c = c.getParent()) {
                c.getBoundsInScreen(r);
                if (r.height() > sn.h * 0.15) return false;
                if (c.isClickable()) return c.isEnabled() && c.performAction(AccessibilityNodeInfo.ACTION_CLICK);
            }
        } catch (Exception e) { /* 못 누름 */ }
        return false;
    }

    private void failedRecord(String name, String why) { failedRecord(name, why, null); }

    private void failedRecord(String name, String why, Snap sn) {
        JSONObject rec = new JSONObject();
        AiCall.put(rec, "t", System.currentTimeMillis());
        AiCall.put(rec, "number", ringNumber == null ? "" : ringNumber);
        AiCall.put(rec, "name", name == null ? "" : name);
        AiCall.put(rec, "summary", why);
        AiCall.put(rec, "failed", true);
        if (sn != null) AiCall.put(rec, "snap", ScreenChat.snapshot(sn.items, sn.w, sn.h, 1500));   // 단추 이름을 맞추려고 화면 구조를 남긴다(번호는 가림)
        t("못 받음으로 기록: " + why);
        AiCall.put(rec, "trace", new JSONArray(callTrace.subList(Math.max(0, callTrace.size() - 100), callTrace.size())));
        AiCall.addLog(this, rec);
        setLive(null, why);
    }

    private void startCallSession() {
        final Session s = new Session(false, ringNumber, lookupName(ringNumber));
        session = s;
        offhookAt = SystemClock.elapsedRealtime();
        fgsStart(s);   // 안드로이드 17: 화면도 포그라운드 서비스도 없는 앱이 내는 소리·음량 조절은 말없이 무시된다
        wakeOn(s.set.optInt("maxSec", 150) + 60);   // 화면이 꺼지면 통화 중 마이크가 막힐 수 있어 통화하는 동안 화면을 켜 둔다
        speakerOn();
        main.postDelayed(() -> { if (session == s) volumesUp(); }, 400);   // 포그라운드가 켜진 뒤에 음량을 올린다
        main.postDelayed(() -> ensureSpeaker(1), 700);
        // 인사는 스피커가 켜진 것을 확인한 뒤에 한다(수화기로 첫마디가 나가면 상대가 못 듣는다). 끝내 확인되지 않아도 4.5초 뒤에는 한다
        main.postDelayed(() -> { if (session == s && !s.started) s.begin(); }, 4500);
    }

    /**
     * 삼성 '자동 통화 스크리닝'이 스스로 받은 통화에 AI가 이어서 대답한다(받는 방법이 통화 스크리닝이고 '이어서 대답'이 켜져 있을 때).
     * 내가 직접 받은 보통 통화에 끼지 않도록, 스크리닝 화면이 확실한 것(ScreenChat.screeningStrong)을 두 번 이어 볼 때만 낀다.
     * 알림으로만 스크리닝 중이면 통화 화면을 앞으로 가져온다(화면이 보여야 읽고 쓸 수 있다). 10초 안에 확실하지 않으면 그만둔다
     */
    /** 울리다 '끝남' 소식이 온 뒤: 통화가 살아 있으면(삼성이 스스로 스크리닝) 이어받기를 보고, 아니면 짧게 울리고 끊긴 전화로 적는다 */
    private void afterRingIdle(String num, long ra) {
        if (session != null || !TelephonyManager.EXTRA_STATE_IDLE.equals(lastState)) return;   // 그사이 다른 일이 생겼다
        boolean alive = callAlive();
        boolean mark = false;
        try { mark = ScreenChat.screeningSign(snap().items); } catch (Throwable e) { /* 화면을 못 읽음 */ }
        if (alive || mark) {
            t("울리다 끝남 소식인데 통화는 살아 있어요(" + aliveText() + (mark ? " · 스크리닝 화면 낌새" : "") + ") → 삼성이 스스로 스크리닝했는지 봐요");
            watchJoin(num, true);
            return;
        }
        noteShortRing(num, ra);
    }

    private void stopJoinWatch() {
        if (joinWatch != null) main.removeCallbacks(joinWatch);
        joinWatch = null;
    }

    private void watchJoin(final String num, final boolean fromIdle) {
        JSONObject set = AiCall.settings(this);
        if (!set.optBoolean("on", false) || !"screen".equals(set.optString("route")) || !set.optBoolean("joinAuto", true)) {
            t("AI는 이어받지 않아요 · " + (!set.optBoolean("on", false) ? "AI 꺼짐" : !"screen".equals(set.optString("route")) ? "받는 방법이 통화 스크리닝이 아님" : "‘삼성이 받은 전화에도 이어서 대답’이 꺼짐"));
            return;
        }
        String name = lookupName(num);
        if (!aiTakes(set, num, name)) {   // 사람마다 다르게 'AI가 받지 않기'면 삼성이 받은 통화에도 끼지 않는다
            t("AI는 이어받지 않아요 · " + whyNot(set, num));
            return;
        }
        t(fromIdle ? "삼성이 스스로 스크리닝했는지 확인 중(스크리닝 화면이면 AI가 이어받아요)" : "직접 받았는지, 삼성이 받았는지 확인 중(스크리닝 화면이면 AI가 이어받아요)");
        joinTries = joinHits = joinDead = 0;
        joinMarkSeen = false;
        joinWhy = "";
        final ScreenChat probe = new ScreenChat(SystemClock.elapsedRealtime(), name, num);
        joinWatch = new Runnable() {
            @Override
            public void run() {
                joinWatch = null;
                if (session != null) return;
                if (fromIdle ? TelephonyManager.EXTRA_STATE_RINGING.equals(lastState) : !TelephonyManager.EXTRA_STATE_OFFHOOK.equals(lastState)) return;
                Snap sn = null;
                try {
                    sn = snap();
                    String why = probe.strongWhy(sn.items, sn.w);
                    boolean mark = ScreenChat.screeningSign(sn.items);   // '통화 어시스트'만으로는 아니다(보통 통화 화면에도 있다)
                    if (mark) joinMarkSeen = true;
                    if (fromIdle && !mark && !why.startsWith("확실") && TelephonyManager.EXTRA_STATE_IDLE.equals(lastState) && !callAlive()) {
                        if (++joinDead >= 3) {   // 통화도 스크리닝 화면도 없다: 끝난 통화다
                            t("이어받지 않음 · 통화가 끝났어요(" + aliveText() + ")");
                            return;
                        }
                    } else {
                        joinDead = 0;
                    }
                    if (!why.equals(joinWhy)) {
                        joinWhy = why;
                        t("스크리닝 화면 확인(" + (joinTries + 1) + "번째): " + why + (mark ? " · 스크리닝 낌새 있음" : ""));
                    }
                    if (why.startsWith("확실")) {
                        if (++joinHits >= 2) {
                            answeredBy = "screen-auto";
                            t("삼성 통화 스크리닝이 확실 → AI가 이어받아요");
                            startScreenSession(num);
                            return;
                        }
                    } else {
                        joinHits = 0;
                        if ((joinTries == 2 || joinTries == 8) && mark) {
                            showInCall();   // 알림으로만 스크리닝 중이면 화면이 보여야 읽고 쓸 수 있다
                            t("통화 화면을 앞으로 가져옴");
                        }
                    }
                } catch (Throwable e) {
                    t("오류(스크리닝 확인): " + errText(e));
                }
                if (++joinTries < 25) {
                    joinWatch = this;
                    main.postDelayed(this, 700);
                    return;
                }
                t("이어받지 않음 · 17초 동안 스크리닝 화면이 확실하지 않았어요" + (joinMarkSeen ? "(스크리닝 표시는 봤어요)" : "(직접 받은 통화로 봄)"));
                if (joinMarkSeen) failedRecord(lookupName(num), "삼성 통화 스크리닝은 시작됐는데 AI가 이어받지 못했어요(스크리닝 화면을 확실히 알아보지 못했어요)", sn);
            }
        };
        main.postDelayed(joinWatch, 600);
    }

    /** 삼성 통화 스크리닝으로 받았다: 소리는 건드리지 않고(스피커·음량·포그라운드 서비스 없음) 화면으로만 대화한다 */
    private void startScreenSession(String num) {
        t("AI 시작 · 통화 스크리닝 화면으로 대화(" + ("screen-auto".equals(answeredBy) ? "삼성 스크리닝이 먼저 받은 통화" : "이 앱이 단추를 누름") + ")");
        try {
            final Session s = new Session(false, num, lookupName(num), true);
            session = s;
            offhookAt = SystemClock.elapsedRealtime();
            wakeOn(s.set.optInt("maxSec", 150) + 60);   // 화면이 꺼지면 스크리닝 화면을 읽고 쓰기 어렵다
            s.beginScreen();
        } catch (Throwable e) {
            t("오류(AI 시작): " + errText(e));
            Session s = session;
            session = null;
            if (s != null) {
                try { s.finish("오류로 멈춤"); } catch (Throwable e2) { t("오류(멈추기): " + errText(e2)); }
            } else {
                failedRecord(lookupName(num), "AI를 시작하지 못했어요(앱 오류: " + e.getClass().getSimpleName() + ")", null);
            }
        }
    }

    /** 스피커 확인이 끝났다(켜졌거나, 세 번 해 보고 포기): 인사한다. 통화 소리 길이 열리도록 받은 뒤 1.5초는 기다린다 */
    private void speakerSettled(Session s) {
        long wait = Math.max(300, 1500 - (SystemClock.elapsedRealtime() - offhookAt));
        main.postDelayed(() -> { if (session == s && !s.started) s.begin(); }, wait);
    }

    // ---------- 포그라운드 서비스(AI가 통화를 맡은 동안만) ----------
    private void fgsStart(Session s) {
        fgsState = "start";
        try {
            CallFgs.note = buildNoti(NOTI_LIVE, CH_LIVE, "AI 비서가 통화 중이에요", s.who() + " 전화를 대신 받았어요", true, true);
            startForegroundService(new Intent(this, CallFgs.class));
        } catch (Exception e) {   // 뒤에서 켜기가 막힌 경우(ForegroundServiceStartNotAllowedException 등): 포그라운드 없이 계속한다
            fgsState = "denied " + e.getClass().getSimpleName();
        }
    }

    private void fgsStop() {
        if (fgsState.isEmpty()) return;
        try { stopService(new Intent(this, CallFgs.class)); } catch (Exception e) { /* 무시 */ }
        CallFgs.note = null;
        fgsState = "";
    }

    /**
     * AI가 통화를 맡은 동안만 켜 두는 포그라운드 서비스.
     * 안드로이드 17부터는 보이는 화면이나 포그라운드 서비스가 없는 앱이 소리를 내거나 음량을 바꾸면 오류 없이 무시된다(백그라운드 오디오 강화).
     * 그래서 대신 받을 때 이것을 켜서 AI 목소리와 음량 조절이 막히지 않게 한다. 알림은 'AI 비서가 통화 중이에요'와 같은 것을 쓴다
     */
    public static class CallFgs extends Service {
        static volatile Notification note;

        @Override
        public IBinder onBind(Intent i) { return null; }

        @Override
        public int onStartCommand(Intent i, int flags, int startId) {
            Notification n = note;
            if (n == null) n = new Notification.Builder(this, CH).setSmallIcon(android.R.drawable.sym_call_incoming).setContentTitle("AI 비서가 통화 중이에요").build();
            try {
                if (Build.VERSION.SDK_INT >= 29) startForeground(NOTI_LIVE, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK);
                else startForeground(NOTI_LIVE, n);
                fgsState = "ok";
            } catch (Exception e) {
                fgsState = "denied " + e.getClass().getSimpleName();
                stopSelf();
            }
            return START_NOT_STICKY;
        }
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
        boolean screening = !TelephonyManager.EXTRA_STATE_OFFHOOK.equals(lastState);   // 스크리닝 중(소리 처리 상태)이면 끊기 단추가 '거절'일 수 있다
        if (ok || clickWord(END_WORDS, false) || (screening && clickWord(REJECT_WORDS, false))) return;
        // 통화 화면이 뒤에 있으면 버튼을 못 찾는다: 앞으로 가져와 한 번 더
        showInCall();
        main.postDelayed(() -> {
            if (TelephonyManager.EXTRA_STATE_OFFHOOK.equals(lastState)) clickWord(END_WORDS, false);
            else if (callAlive() && !clickWord(END_WORDS, false) && !clickWord(REJECT_WORDS, false)) t("끊기 단추를 찾지 못했어요(상대가 끊을 때까지 둬요)");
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
            speakerSettled(s);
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
            speakerSettled(s);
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

    private boolean screenOn() {
        try {
            PowerManager pm = (PowerManager) getSystemService(POWER_SERVICE);
            return pm == null || pm.isInteractive();
        } catch (Exception e) {
            return true;
        }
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
        List<AccessibilityNodeInfo> roots = new ArrayList<>(), others = new ArrayList<>();
        try {
            for (AccessibilityWindowInfo w : getWindows()) {
                AccessibilityNodeInfo r = w.getRoot();
                if (r == null) continue;
                CharSequence pk = r.getPackageName();
                if (pk != null && ScreenChat.callPkg(pk.toString())) roots.add(r);   // 전화 앱 창을 먼저 읽는다(다른 앱 화면이 길면 읽는 한도에 걸린다)
                else others.add(r);
            }
            roots.addAll(others);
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

    // ---------- 화면 읽기(통화 스크리닝) ----------
    /** 지금 화면의 요소들(ScreenChat.Item)과 실제 노드. 보이는 것만, 노드 700개까지 */
    static final class Snap {
        final List<ScreenChat.Item> items = new ArrayList<>();
        final List<AccessibilityNodeInfo> nodes = new ArrayList<>();
        int w, h;

        AccessibilityNodeInfo node(int idx) { return idx >= 0 && idx < nodes.size() ? nodes.get(idx) : null; }
    }

    private Snap snap() {
        Snap sn = new Snap();
        try {
            android.util.DisplayMetrics dm = getResources().getDisplayMetrics();
            sn.w = dm.widthPixels;
            sn.h = dm.heightPixels;
        } catch (Exception e) {
            sn.w = 1080;
            sn.h = 2340;
        }
        List<AccessibilityNodeInfo> roots = new ArrayList<>(), others = new ArrayList<>();
        try {
            for (AccessibilityWindowInfo w : getWindows()) {
                AccessibilityNodeInfo r = w.getRoot();
                if (r == null) continue;
                CharSequence pk = r.getPackageName();
                if (pk != null && ScreenChat.callPkg(pk.toString())) roots.add(r);   // 전화 앱 창을 먼저 읽는다(다른 앱 화면이 길면 읽는 한도에 걸린다)
                else others.add(r);
            }
            roots.addAll(others);
        } catch (Exception e) { /* 창 목록을 못 읽으면 지금 창만 */ }
        if (roots.isEmpty()) {
            try {
                AccessibilityNodeInfo active = getRootInActiveWindow();
                if (active != null) roots.add(active);
            } catch (Exception e) { /* 무시 */ }
        }
        Rect r0 = new Rect();
        for (AccessibilityNodeInfo root : roots) {
            try {
                root.getBoundsInScreen(r0);
                if (r0.right > sn.w + 8) sn.w = r0.right;   // 실제 화면이 더 넓게 잡히는 기종(내비게이션 바 등)
                if (r0.bottom > sn.h + 8) sn.h = r0.bottom;
            } catch (Exception e) { /* 무시 */ }
            walk(root, 0, sn);
        }
        return sn;
    }

    private void walk(AccessibilityNodeInfo n, int depth, Snap sn) {
        if (n == null || depth > 40 || sn.nodes.size() >= 700) return;
        try {
            if (!n.isVisibleToUser()) return;
            CharSequence tx = n.getText(), ds = n.getContentDescription();
            String hint = "";
            if (Build.VERSION.SDK_INT >= 26) {
                CharSequence h = n.getHintText();
                if (h != null) hint = h.toString();
                if (n.isShowingHintText()) {   // 비어 있는 입력 칸이 안내 글을 글자로 보여 주는 경우
                    if (hint.isEmpty() && tx != null) hint = tx.toString();
                    tx = null;
                }
            }
            boolean edit = n.isEditable(), click = n.isClickable();
            if ((tx != null && tx.length() > 0) || (ds != null && ds.length() > 0) || edit || click || !hint.isEmpty()) {
                Rect r = new Rect();
                n.getBoundsInScreen(r);
                CharSequence cls = n.getClassName(), pkg = n.getPackageName();
                sn.items.add(new ScreenChat.Item(sn.nodes.size(), tx == null ? "" : tx.toString(), ds == null ? "" : ds.toString(), hint,
                    cls == null ? "" : cls.toString(), n.getViewIdResourceName(), pkg == null ? "" : pkg.toString(),
                    r.left, r.top, r.right, r.bottom, edit, click));
                sn.nodes.add(n);
            }
            for (int i = 0; i < n.getChildCount(); i++) walk(n.getChild(i), depth + 1, sn);
        } catch (Exception e) { /* 화면이 바뀌는 중: 이번 것만 건너뛴다 */ }
    }

    /**
     * 단추만 누른다: 글자가 누를 수 없는 것이면 3단계 위까지 올라가되, 단추 크기(화면 너비 70%·높이 25% 이하)인 것만.
     * 받기 화면 전체 같은 큰 틀을 눌러 전화를 그냥 받아 버리는 일을 막는다
     */
    private static boolean clickSmall(AccessibilityNodeInfo n, Snap sn) {
        AccessibilityNodeInfo c = n;
        Rect r = new Rect();
        try {
            for (int up = 0; c != null && up <= 3; up++, c = c.getParent()) {
                c.getBoundsInScreen(r);
                if (r.width() > sn.w * 0.7 || r.height() > sn.h * 0.25) return false;
                if (c.isClickable()) return c.isEnabled() && c.performAction(AccessibilityNodeInfo.ACTION_CLICK);
            }
        } catch (Exception e) { /* 못 누름 */ }
        return false;
    }

    /** 노드를 누른다(누를 수 없으면 climb단계 위 부모까지 올라가 누를 수 있는 것을) */
    private static boolean clickNode(AccessibilityNodeInfo n, int climb) {
        AccessibilityNodeInfo c = n;
        int up = 0;
        try {
            while (c != null && !c.isClickable() && up++ < climb) c = c.getParent();
            return c != null && c.isClickable() && c.isEnabled() && c.performAction(AccessibilityNodeInfo.ACTION_CLICK);
        } catch (Exception e) {
            return false;
        }
    }

    /** 이 번호의 연락처 id(없으면 -1): 사람마다 다르게에서 번호가 바뀌어도 같은 사람으로 알아보려고 */
    private long lookupContactId(String number) {
        if (number == null || number.trim().isEmpty() || checkSelfPermission(Manifest.permission.READ_CONTACTS) != PackageManager.PERMISSION_GRANTED) return -1;
        Uri u = Uri.withAppendedPath(ContactsContract.PhoneLookup.CONTENT_FILTER_URI, Uri.encode(number));
        try (Cursor c = getContentResolver().query(u, new String[]{ContactsContract.PhoneLookup._ID}, null, null, null)) {
            if (c != null && c.moveToFirst()) return c.getLong(0);
        } catch (Exception e) { /* 못 찾으면 -1 */ }
        return -1;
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
    /** 고른 목소리 · 높낮이 · 빠르기(slow면 10% 남짓 천천히) */
    private void applyVoice(JSONObject set, boolean media, boolean slow) {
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
    }

    private void speakTts(String text, JSONObject set, boolean media, boolean slow, Runnable next) {
        final String spoken = CallBrain.speakable(text);
        if (!ttsReady) {
            main.postDelayed(next, 400);
            return;
        }
        applyVoice(set, media, slow);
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

    /**
     * 통화 중 말하기: 목소리 엔진이 직접 소리를 내게 하지 않고 파일로 만든 뒤 이 앱이 튼다.
     * 엔진은 다른 앱이라 뒤에서 내는 소리가 안드로이드 17에서 말없이 막힐 수 있고, 이 앱은 통화 동안 포그라운드 서비스를 켜 두기 때문이다.
     * 파일을 못 만들면(엔진 오류 · 너무 늦음) 예전처럼 엔진이 직접 말한다
     */
    private void speakViaFile(Session s, String text, JSONObject set, boolean media, boolean slow, Runnable next) {
        if (!ttsReady) {
            speakTts(text, set, media, slow, next);
            return;
        }
        final String spoken = CallBrain.speakable(text);
        applyVoice(set, media, slow);
        final File f = new File(getCacheDir(), "say-" + (uttNo % 3) + ".wav");   // 돌려 쓴다(앞 문장을 트는 중에 다음 문장을 만들어도 겹치지 않게)
        final String id = "file" + (++uttNo);
        final int[] state = {0};   // 0 만드는 중 · 1 끝(틀었거나 엔진으로 넘김)
        final Runnable viaEngine = () -> {
            if (state[0] != 0) return;
            state[0] = 1;
            ttsDone.remove(id);
            AiCall.put(s.diag, "ttsPath", "engine");
            speakTts(text, set, media, slow, next);
        };
        ttsDone.put(id, () -> {
            if (state[0] != 0) return;
            if (!f.isFile() || f.length() <= 1000) { viaEngine.run(); return; }
            state[0] = 1;
            main.removeCallbacks(viaEngine);
            if (!s.diag.has("ttsPath")) AiCall.put(s.diag, "ttsPath", "file");
            playClip(f, text, set, media, slow, next);
        });
        int r;
        try {
            if (f.exists() && !f.delete()) throw new IllegalStateException("busy");
            r = tts.synthesizeToFile(spoken, new Bundle(), f, id);
        } catch (Exception e) {
            r = TextToSpeech.ERROR;
        }
        if (r != TextToSpeech.SUCCESS) {
            viaEngine.run();
            return;
        }
        main.postDelayed(viaEngine, 3000L + spoken.length() * 40L);   // 만들기가 너무 늦으면 엔진이 직접 말한다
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
    // 인식기 목록이 앱에 보이지 않는 폰도 있다(안드로이드 17 갤럭시에서 목록은 비었지만 기본 인식기는 설정돼 있었다).
    // 그래서 목록 · 기기 안 인식기 · 설정의 기본 인식기 중 하나라도 있으면 써 보고, 정말 되는지는 '시험하기'가 확인한다.
    static boolean sttPossible(Context c) {
        if (Build.VERSION.SDK_INT < 33) return false;
        try { if (SpeechRecognizer.isRecognitionAvailable(c)) return true; } catch (Exception e) { /* 아래로 */ }
        try { if (SpeechRecognizer.isOnDeviceRecognitionAvailable(c)) return true; } catch (Exception e) { /* 아래로 */ }
        return defaultRecognizer(c) != null;
    }

    /** 폰 설정의 기본 음성 인식기(예: com.google.android.tts/…GoogleTTSRecognitionService). 없으면 null */
    static ComponentName defaultRecognizer(Context c) {
        try {
            String s = Settings.Secure.getString(c.getContentResolver(), "voice_recognition_service");
            if (s == null || s.trim().isEmpty()) return null;
            return ComponentName.unflattenFromString(s.trim());
        } catch (Exception e) {
            return null;
        }
    }

    /** 원인을 찾기 위한 정보: 앱에 보이는 인식기 수 · 기본 인식기 · 기기 안 인식기 */
    static JSONObject sttInfo(Context c) {
        JSONObject o = new JSONObject();
        try {
            List<ResolveInfo> l = c.getPackageManager().queryIntentServices(new Intent("android.speech.RecognitionService"), 0);
            o.put("visible", l == null ? 0 : l.size());
            ComponentName cn = defaultRecognizer(c);
            o.put("default", cn == null ? "" : cn.getPackageName());
            o.put("onDevice", Build.VERSION.SDK_INT >= 31 && SpeechRecognizer.isOnDeviceRecognitionAvailable(c));
        } catch (Exception e) {
            try { o.put("error", e.getClass().getSimpleName()); } catch (Exception ignored) { /* 무시 */ }
        }
        return o;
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
        ComponentName cn = defaultRecognizer(this);   // 목록에는 안 보여도 설정의 기본 인식기에 직접 연결해 본다
        if (cn != null) {
            engineOut[0] = "default";
            return SpeechRecognizer.createSpeechRecognizer(this, cn);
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
        boolean anySound;   // 0이 아닌 소리가 한 번이라도 들어왔나(막힌 마이크는 0만 준다)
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
                if (sum > 0) anySound = true;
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
            if (frames > 25 && !anySound && error.isEmpty()) error = "silent";   // 0.5초 넘게 0만 왔다: 폰이 통화 중 마이크를 막고 있다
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
        final boolean practice, viaScreen;
        final String number, name;
        final long t0 = System.currentTimeMillis();
        final JSONObject set;
        final JSONObject diag = new JSONObject();
        final CallBrain brain;
        final ByteArrayOutputStream heard = new ByteArrayOutputStream();
        String speakerHow = "";
        boolean started, stopped, urgentSent, inCallShown;
        int tickErrors;   // 통화 스크리닝 화면으로 대화하다 난 오류 수
        boolean idleAfterOffhook;   // 스크리닝 통화 중에 '연결됨' 다음 '끝남' 소식이 왔다(진짜 끝일 가능성이 높다)
        Boolean aliveAtStart;       // 시작할 때 폰이 통화 중이라고 알려 줬나(그렇다면 나중에 '통화 없음'도 믿는다)
        int deadTicks;
        long aliveCheckAt;
        boolean ownerSoonPending;   // 내가 알림에서 '곧 전화한다고 전하기'를 골랐다(말하기 방식: 상대 말이 끝나면 그 말을 한다)
        int sttOk, sttFail, maxLevel, turns, silentTurns;
        int cantHear;          // 상대가 처음부터 "여보세요"·"안 들려요"만 한 번 수(폰 스피커 방식: AI 목소리가 안 가는 낌새)
        boolean contentSeen;   // 상대가 용건이 있는 말을 했다(AI 목소리가 들린다는 뜻)
        int sayNo;   // 말할 때마다 하나씩 늘린다: 끊긴 앞말의 늦은 '끝남' 소식이 다음 순서를 움직이지 않게
        int knownCount;   // 스팸으로 기억한 번호면 지난번까지 몇 번 왔나
        String knownWhyText;   // 그 까닭(Gemini에게 알려 준다)
        Turn turn;
        Runnable timeLimit;

        Session(boolean practice, String number, String name) { this(practice, number, name, false); }

        Session(boolean practice, String number, String name, boolean viaScreen) {
            this.practice = practice;
            this.number = number;
            this.name = name;
            this.viaScreen = viaScreen;
            this.set = AiCall.settings(CallAssistService.this);
            JSONObject test = AiCall.sttTest(CallAssistService.this);
            boolean stt = viaScreen || (sttPossible(CallAssistService.this) && !(test.has("ok") && !test.optBoolean("ok")));   // 통화 스크리닝은 삼성이 글로 바꿔 준다
            brain = new CallBrain(set.optString("owner"), set.optString("status"), name, !stt,
                Calendar.getInstance().get(Calendar.HOUR_OF_DAY), System.nanoTime());
            // "녹음돼요?"에 사실대로(목소리 파일을 남기면 '녹음', 아니면 '적어 둔다'). 통화 스크리닝은 이 앱이 소리를 남기지 않는다
            brain.setKeepsAudio(!viaScreen && (!stt || set.optBoolean("keepAudio", true)));
            if (viaScreen) brain.setEchoCheck(false);   // 화면의 글에는 AI 목소리가 섞이지 않는다
            if (!practice) {   // 번호의 성격: 연락처면 광고로 끊지 않고, 기억한 스팸·070·국제전화면 더 빨리 알아본다
                SpamBook book = AiCall.spamBook(CallAssistService.this);
                boolean contact = name != null;
                SpamBook.Entry known = contact ? null : book.get(number);
                int risk = book.risk(number, contact);
                brain.setCaller(risk, known == null ? null : known.why, known == null ? 0 : known.count, contact);
                knownCount = known == null ? 0 : known.count;
                knownWhyText = known == null ? null : known.why;
                JSONObject rule = ruleNow(set, number);
                if (decides(rule)) AiCall.put(diag, "rule", "ai".equals(rule.optString("act")) ? rule.optInt("wait", 3) + "초" : "off");
                if (rule != null && !rule.optString("call").isEmpty()) {   // 내가 정한 부르는 말
                    brain.setCallAs(rule.optString("call"));
                    AiCall.put(diag, "callAs", rule.optString("call"));
                }
                boolean again = known == null && AiCall.isRepeat(CallAssistService.this, number);   // 3분 안에 같은 번호가 또: 급한 일일 수 있다
                brain.setRepeat(again);
                if (again) AiCall.put(diag, "repeat", true);
                AiCall.put(diag, "risk", risk);
            }
            AiCall.put(diag, "answered", practice ? "practice" : answeredBy);
            AiCall.put(diag, "android", Build.VERSION.SDK_INT);
            if (viaScreen) {
                AiCall.put(diag, "via", "screen");
            } else {
                AiCall.put(diag, "stt", stt ? "try" : (Build.VERSION.SDK_INT < 33 ? "old" : "off"));
                AiCall.put(diag, "tts", ttsReady ? "ok" : "none");   // 목소리 엔진이 없으면 녹음해 둔 문장만 말할 수 있다
            }
            if (!practice) notifyNow(NOTI_LIVE, CH_LIVE, "AI 비서가 통화 중이에요", who() + " 전화를 " + (viaScreen ? "삼성 통화 스크리닝으로 " : "") + "대신 받았어요", true, true);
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
            if (!practice) {   // 통화 모드: 2 = 전화 통화(MODE_IN_CALL) · 3 = 앱 통화(MODE_IN_COMMUNICATION)
                try { AudioManager am = (AudioManager) getSystemService(AUDIO_SERVICE); if (am != null) AiCall.put(diag, "mode", am.getMode()); } catch (Exception e) { /* 무시 */ }
            }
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
            else if (!practice) speakViaFile(this, text, set, media, slow, go);   // 진짜 통화: 이 앱이 직접 튼다(안드로이드 17 소리 제한 대비)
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
            main.removeCallbacks(screenTick);
            if (viaScreen && drv != null) {   // 통화 스크리닝 진행 기록을 점검 결과에 옮긴다
                try {
                    drv.close();
                    for (String nt : drv.takeNotes()) t("AI: " + nt);
                } catch (Throwable e) { t("오류(끝내기): " + errText(e)); }
                for (java.util.Map.Entry<String, Object> e : drv.diag.entrySet()) AiCall.put(diag, e.getKey(), e.getValue());
            }
            if (!practice) t("AI 끝 · " + reason + (viaScreen && drv != null ? " · 들은 말 " + drv.heardCount + " · 보낸 말 " + drv.sentCount : ""));
            if (viaScreen && !practice) {   // 스크리닝 통화는 '끝남' 소식으로 끝나지 않는다: 그 소식이 하던 정리를 여기서
                screenEndAt = SystemClock.elapsedRealtime();
                screenEndNumber = number;
                screenClickAt = 0;
                final long endAt0 = screenEndAt;
                main.postDelayed(() -> {
                    if (screenEndAt != endAt0 || TelephonyManager.EXTRA_STATE_RINGING.equals(lastState)) return;
                    if (!callAlive()) {
                        screenEndAt = 0;
                        t("앞 통화가 완전히 끝남 · 다음 전화는 바로 다시 걸어도 새 전화로 받아요");
                    }
                }, 2500);
                if (number != null && !number.trim().isEmpty()) AiCall.noteRing(CallAssistService.this, number);   // 3분 안에 또 걸면 '다시 건 전화'
                if (ringNumber != null) lastRingNumber = ringNumber;
                ringNumber = null;   // 다음 전화의 첫 소식에 번호가 없어도 이 번호로 보지 않게
            }
            stopTurn();
            stopVoice();
            if (!practice) {
                AiCall.put(diag, "fgs", fgsState.isEmpty() ? "none" : fgsState);
                volumesBack();
                speakerReset();
                wakeOff();
                fgsStop();
            }
            session = null;
            JSONObject rec = new JSONObject();
            AiCall.put(rec, "t", t0);
            AiCall.put(rec, "sec", (System.currentTimeMillis() - t0) / 1000);
            AiCall.put(rec, "number", number == null ? "" : number);
            AiCall.put(rec, "name", name == null ? "" : name);
            AiCall.put(rec, "practice", practice);
            String aiMemo = "";
            if (viaScreen && drv != null && drv.llmUsed > 0) {   // Gemini가 대답한 통화: Gemini가 본 표시를 합치고, Gemini의 정리를 요약으로
                brain.mergeAi(drv.llmUrgent, drv.llmCallback, drv.llmSpam, drv.llmScam);
                aiMemo = drv.memo;
                AiCall.put(rec, "by", "gemini");
            }
            final String sum = aiMemo.isEmpty() ? brain.summary() : brain.summaryWith(aiMemo, false, false, false, false);
            AiCall.put(rec, "summary", sum);
            AiCall.put(rec, "urgent", brain.urgent);
            AiCall.put(rec, "callback", brain.callback);
            AiCall.put(rec, "later", brain.later);
            AiCall.put(rec, "sales", brain.sales);
            AiCall.put(rec, "spam", brain.sales || brain.phishing);
            if (brain.spamWhy != null) AiCall.put(rec, "spamWhy", brain.spamWhy);
            AiCall.put(rec, "phishing", brain.phishing);
            AiCall.put(rec, "money", brain.money);
            if (brain.isRepeat()) AiCall.put(rec, "repeat", true);
            if ("soon".equals(diag.optString("owner"))) AiCall.put(rec, "ownerSoon", true);
            if (!practice) AiCall.put(rec, "kind", SpamBook.kindLabel(SpamBook.kind(number)));
            if (knownCount > 0) AiCall.put(rec, "known", knownCount);
            AiCall.put(rec, "mode", viaScreen ? "screen" : brain.isRecordMode() ? "record" : "stt");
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
            if (!viaScreen) {
                AiCall.put(diag, "level", maxLevel);
                AiCall.put(diag, "sttOk", sttOk);
                AiCall.put(diag, "sttFail", sttFail);
                AiCall.put(diag, "turns", turns);
            }
            AiCall.put(rec, "diag", diag);
            if (!practice) AiCall.put(rec, "trace", new JSONArray(callTrace.subList(Math.max(0, callTrace.size() - 100), callTrace.size())));
            AiCall.addLog(CallAssistService.this, rec);
            if (!practice && !viaScreen) uplinkResult(this);
            if (!practice && number != null && !number.trim().isEmpty() && name == null) {   // 번호를 기억한다(연락처에 있는 사람은 빼고)
                if (brain.spamWhy != null) AiCall.rememberSpam(CallAssistService.this, number, brain.spamWhy);
                else if (brain.turns == 0 && brain.messages.isEmpty() && (System.currentTimeMillis() - t0) < 10000 && "통화가 끊김".equals(reason)) {
                    AiCall.spamHint(CallAssistService.this, number, "silent");   // 받자마자 말없이 끊었다(자동 발신기에 흔하다): 두 번이면 기억
                }
            }
            cancelNoti(NOTI_LIVE);
            if (!practice) {
                String title, text = sum;
                String ch = CH;
                String dial = number != null && !number.trim().isEmpty() ? number : null;   // '전화 걸기'·'문자 보내기' 버튼(광고·사기·돈 얘기에는 없다)
                if (brain.phishing) {
                    ch = CH_URGENT;
                    dial = null;
                    title = "보이스피싱 의심 전화 · " + who();
                    text = "돈을 보내거나 앱을 깔거나 인증번호를 알려 주지 마세요. 의심되면 112에 신고하세요. — " + text;
                } else if (brain.money) {
                    ch = CH_URGENT;
                    dial = null;   // 이 번호로 되걸지 말고, 알던 번호로 직접 확인하게
                    title = "돈 얘기가 있었어요 · " + who();
                    text = "가족이나 아는 사람이라고 해도 꼭 직접 확인하세요. — " + text;
                } else if (brain.urgent) {
                    ch = CH_URGENT;
                    title = "급한 전화 · " + who();
                } else if (brain.sales) {
                    ch = CH_QUIET;   // 거절하고 끊은 광고: 알림음 없이 기록만
                    dial = null;
                    title = (brain.spamWhy != null ? brain.spamWhy : "광고") + " 전화 · " + who();
                } else if (name == null && brain.turns == 0 && brain.messages.isEmpty() && (System.currentTimeMillis() - t0) < 10000 && "통화가 끊김".equals(reason)) {
                    ch = CH_QUIET;   // 모르는 번호가 AI 목소리를 듣자마자 말없이 끊었다(자동 발신에 흔하다): 소리 없이 기록만
                    title = "말없이 끊은 전화 · " + who();
                } else if (brain.isRepeat()) {
                    ch = CH_URGENT;   // 3분 안에 또 건 전화: 급한 일일 수 있다
                    title = "다시 건 전화 · " + who();
                } else {
                    title = "AI가 받은 전화 · " + who();
                }
                notifyNow(NOTI_DONE, ch, title, text, false, 0, dial);
            }
            setLive(null, practice ? "연습 끝" : "통화 끝 · " + reason);
            settingsChanged();   // 통화 중에 목소리 엔진을 바꿨으면 이제 바꾼다
        }

        void live(String phase) { setLive(this, phase); }

        // ---------- 삼성 통화 스크리닝 화면으로 하는 대화(진행은 ScreenDriver, 여기서는 화면 읽기와 누르기만) ----------
        ScreenDriver drv;
        int spkChecks;
        final Runnable screenTick = this::screenTick;

        void beginScreen() {
            if (stopped || started) return;
            started = true;
            long now = SystemClock.elapsedRealtime();
            boolean clicked = "screen".equals(diag.optString("answered"));   // 이 앱이 단추를 눌러 시작했나(삼성이 스스로 받은 것이 아니다)
            drv = new ScreenDriver(brain, new ScreenChat(now, name, number), clicked, now, set.optInt("maxSec", 150) * 1000L);
            useGemini();
            live("통화 스크리닝 화면 읽는 중");
            main.postDelayed(screenTick, 600);
        }

        /** Gemini 키가 있으면 상대 말마다 Gemini가 대답을 짓게 한다(늦거나 안 되면 대화 규칙 대답) */
        void useGemini() {
            final String key = AiCall.gemKey(CallAssistService.this);
            if (key.isEmpty() || !set.optBoolean("gem", true)) {
                t(key.isEmpty() ? "Gemini 키 없음 · 대화 규칙으로 대답" : "Gemini 꺼 둠 · 대화 규칙으로 대답");
                return;
            }
            final Gem.Ctx ctx = gemCtx();
            final Session me = this;
            drv.llm = (seq, talk, disclosed) -> gemPool.execute(() -> {
                Gem.Answer a;
                try {
                    a = Gem.ask(Gem.HTTP, key, AiCall.gemModel(CallAssistService.this), ctx, talk, disclosed, 6000);
                } catch (Throwable e) {
                    a = new Gem.Answer();
                    a.error = "bad";
                    a.detail = e.getClass().getSimpleName();
                }
                final Gem.Answer fa = a;
                if (fa.ok) AiCall.setGemModel(CallAssistService.this, fa.model);
                AiCall.gemStatus(CallAssistService.this, fa);
                main.post(() -> {
                    if (session != me || me.stopped || me.drv == null) return;
                    try {
                        me.drv.llmAnswer(seq, fa, SystemClock.elapsedRealtime());
                        for (String nt : me.drv.takeNotes()) t("AI: " + nt);
                    } catch (Throwable e) {
                        t("오류(Gemini 대답): " + errText(e));
                    }
                });
            });
            AiCall.put(diag, "gem", "on");
            t("Gemini 켜짐 · 상대 말마다 Gemini가 대답을 지어요(5초 안에 안 오면 대화 규칙)");
        }

        Gem.Ctx gemCtx() {
            Gem.Ctx c = new Gem.Ctx();
            c.owner = set.optString("owner");
            c.status = set.optString("status");
            c.caller = name == null ? "" : name;
            String addr = brain.addressForAi();
            c.callAs = addr == null ? "" : addr;
            if (name == null && number != null && !number.trim().isEmpty()) {
                String k = SpamBook.kind(number);
                c.numberKind = "mobile".equals(k) ? "" : SpamBook.kindLabel(k);
            } else if (name == null) {
                c.numberKind = "발신번호 없음";
            }
            c.knownSpam = knownWhyText == null ? "" : knownWhyText;
            c.repeat = brain.isRepeat();
            c.viaScreen = viaScreen;
            c.hour = Calendar.getInstance().get(Calendar.HOUR_OF_DAY);
            return c;
        }

        /** 0.4초마다: 화면을 읽어 ScreenDriver에 주고, 돌려준 일(글 넣기 · 누르기 · 끊기 …)을 한다. 오류가 나도 멈추지 않고 기록한다(열 번 넘으면 물러남) */
        void screenTick() {
            if (stopped || drv == null) return;
            try {
                screenTickOnce();
            } catch (Throwable e) {
                if (++tickErrors <= 3) t("오류(화면으로 대화): " + errText(e));
                AiCall.put(diag, "error", errText(e));
                if (tickErrors >= 10) {
                    finish("오류로 멈춤");
                    return;
                }
                if (!stopped) main.postDelayed(screenTick, 400);
            }
        }

        private void screenTickOnce() {
            if (stopped || drv == null) return;
            long now = SystemClock.elapsedRealtime();
            if (!TelephonyManager.EXTRA_STATE_OFFHOOK.equals(lastState) && now - aliveCheckAt >= 900) {
                // 스크리닝 중(소리 처리 상태)에는 상대가 끊어도 전화 상태 방송이 오지 않는다: 통화가 살아 있나 직접 본다
                aliveCheckAt = now;
                boolean alive = callAlive();
                if (aliveAtStart == null) {
                    aliveAtStart = alive;
                    t("통화가 살아 있는지 보는 법: " + (alive ? "폰이 알려 줘요" : "폰이 안 알려 줘서 화면으로 봐요") + " · " + aliveText());
                }
                if (alive) deadTicks = 0;
                else if ((Boolean.TRUE.equals(aliveAtStart) || idleAfterOffhook) && ++deadTicks >= 2) {
                    t("통화가 끝남 · " + aliveText());
                    finish("통화가 끊김");
                    return;
                }
            }
            // 스크리닝 중에 통화 소리가 스피커로 나오고 있나(삼성 '듣기'를 켰거나 스피커가 켜짐): 폰에서 상대 목소리가 들린다. 기록에만 남긴다
            if (++spkChecks % 10 == 1 && !diag.has("spk") && speakerIsOn()) AiCall.put(diag, "spk", "on");
            Snap sn = snap();
            List<ScreenDriver.Act> acts = drv.tick(sn.items, sn.w, sn.h, now, screenOn());
            for (String nt : drv.takeNotes()) t("AI: " + nt);
            if ((brain.urgent || drv.llmUrgent) && !urgentSent) {
                urgentSent = true;
                String sm = drv.memo.isEmpty() ? brain.summary() : drv.memo;
                if (brain.money) notifyNow(NOTI_URGENT, CH_URGENT, "급하다며 돈 얘기를 해요 · " + who(), "꼭 직접 확인하세요. — " + sm, false, false);
                else notifyNow(NOTI_URGENT, CH_URGENT, "급한 전화예요 · " + who(), sm, false, false);
            }
            for (ScreenDriver.Act a : acts) {
                switch (a.kind) {
                    case ScreenDriver.Act.HANG_UP:
                        hangUp(a.text);
                        return;
                    case ScreenDriver.Act.FINISH:
                        // 스크리닝 화면이 사라졌는데 통화도 없다: 내가 받은 게 아니라 끊긴 것
                        finish("직접 통화".equals(a.text) && !TelephonyManager.EXTRA_STATE_OFFHOOK.equals(lastState) && !callAlive() ? "통화가 끊김" : a.text);
                        return;
                    case ScreenDriver.Act.SHOW:
                        showInCall();
                        break;
                    case ScreenDriver.Act.WAKE:
                        wakeOn(set.optInt("maxSec", 150) + 60);
                        break;
                    default:
                        if (!perform(a, sn)) drv.failed(a, sn.items, sn.w, sn.h);
                }
            }
            live(drv.thinking() ? "Gemini가 대답을 짓는 중" : drv.speaking(now) ? "말하는 중" : "듣는 중");
            main.postDelayed(screenTick, 400);
        }

        /** 글 넣기 · 누르기 · 키보드의 보내기. 노드가 사라졌거나 거절되면 false */
        boolean perform(ScreenDriver.Act a, Snap sn) {
            AccessibilityNodeInfo n = sn.node(a.idx);
            if (n == null) return false;
            try {
                switch (a.kind) {
                    case ScreenDriver.Act.SET_TEXT:
                        n.performAction(AccessibilityNodeInfo.ACTION_FOCUS);
                        Bundle b = new Bundle();
                        b.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, a.text);
                        if (n.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, b)) return true;
                        t("AI: 글 넣기가 거절돼 붙여넣기로 다시");
                        return pasteInto(n, a.text);   // 글 넣기를 받지 않는 입력 칸: 클립보드로 붙여 넣는다
                    case ScreenDriver.Act.PASTE:
                        return pasteInto(n, a.text);
                    case ScreenDriver.Act.CLICK: {
                        if (a.climb < 0) {   // 앞서 누른 것이 말없이 무시됐다: 이번에는 화면을 직접 먼저
                            if (tapNode(n)) {
                                t("AI: ‘" + a.text + "’ 다시 누르기 · 화면을 직접 눌렀어요");
                                AiCall.put(diag, "tap_" + a.text, "again");
                                return true;
                            }
                            return clickNode(n, 1);
                        }
                        if (clickNode(n, a.climb)) return true;
                        // 접근성 '누르기'를 안 받는 단추가 있다(실제 갤럭시의 '텍스트 통화'): 그 자리를 손가락처럼 눌러 본다
                        String why = clickWhy(n);
                        if (("reveal".equals(a.text) || "confirm".equals(a.text) || "send".equals(a.text)) && tapNode(n)) {
                            t("AI: ‘" + a.text + "’ 단추가 접근성 누르기를 안 받아(" + why + ") 화면을 직접 눌렀어요");
                            AiCall.put(diag, "tap_" + a.text, why);
                            return true;
                        }
                        t("AI: 누르기 실패(" + a.text + " · " + why + ")");
                        return false;
                    }
                    case ScreenDriver.Act.IME:
                        return Build.VERSION.SDK_INT >= 30 && n.performAction(AccessibilityNodeInfo.AccessibilityAction.ACTION_IME_ENTER.getId());
                    default:
                        return true;
                }
            } catch (Exception e) {
                return false;
            }
        }
    }

    /** 왜 못 눌렀나(진행 기록용): 누를 수 있나 · 켜져 있나 */
    private static String clickWhy(AccessibilityNodeInfo n) {
        try {
            return "누름 " + (n.isClickable() ? "o" : "x") + " · 켜짐 " + (n.isEnabled() ? "o" : "x") + " · 보임 " + (n.isVisibleToUser() ? "o" : "x");
        } catch (Exception e) {
            return "노드 사라짐";
        }
    }

    /** 노드 가운데를 손가락으로 누르듯 누른다(접근성 서비스의 몸짓 보내기, 안드로이드 7+) */
    private boolean tapNode(AccessibilityNodeInfo n) {
        if (Build.VERSION.SDK_INT < 24) return false;
        try {
            Rect r = new Rect();
            n.getBoundsInScreen(r);
            if (r.isEmpty()) return false;
            android.graphics.Path p = new android.graphics.Path();
            p.moveTo(r.exactCenterX(), r.exactCenterY());
            android.accessibilityservice.GestureDescription g = new android.accessibilityservice.GestureDescription.Builder()
                .addStroke(new android.accessibilityservice.GestureDescription.StrokeDescription(p, 0, 60)).build();
            return dispatchGesture(g, null, null);
        } catch (Exception e) {
            return false;
        }
    }

    /** 클립보드에 글을 넣고 입력 칸에 붙여 넣는다(이미 든 글은 비운 뒤). 글 넣기(SET_TEXT)를 받지 않는 입력 칸에 쓴다 */
    private boolean pasteInto(AccessibilityNodeInfo n, String text) {
        try {
            android.content.ClipboardManager cm = (android.content.ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
            if (cm == null || text == null) return false;
            cm.setPrimaryClip(android.content.ClipData.newPlainText("핀포인트 AI 비서", text));
            n.performAction(AccessibilityNodeInfo.ACTION_FOCUS);
            n.performAction(AccessibilityNodeInfo.ACTION_CLICK);
            Bundle clear = new Bundle();
            clear.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, "");
            n.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, clear);
            return n.performAction(AccessibilityNodeInfo.ACTION_PASTE);
        } catch (Exception e) {
            return false;
        }
    }

    /**
     * 폰 스피커 방식이 끝난 뒤: 상대가 AI 목소리를 들었나. 처음부터 "여보세요"만 하다 끊었으면 못 들은 것으로 센다.
     * 두 통 이어 못 들었으면 받는 방법을 '받지 않기'로 바꾸고 알린다(상대가 말없는 전화를 받는 일이 없게)
     */
    private void uplinkResult(Session s) {
        boolean failed = "fail".equals(s.diag.optString("uplink"));
        int n = AiCall.prefs(this).getInt("uplinkFails", 0);
        if (failed) n++;
        else if (s.contentSeen) n = 0;
        else return;
        AiCall.prefs(this).edit().putInt("uplinkFails", n).apply();
        if (failed && n >= 2 && "speaker".equals(AiCall.settings(this).optString("route"))) {
            AiCall.saveSettings(this, "{\"route\":\"off\"}");
            notifyNow(NOTI_URGENT, CH_URGENT, "AI가 전화를 받지 않게 했어요",
                "두 통 이어 상대가 AI 목소리를 못 들었어요. 이 폰은 통화 중 스피커 소리를 지워요. 갤럭시라면 앱에서 받는 방법을 ‘삼성 통화 스크리닝’으로 바꿔 보세요.", false, false);
        }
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
        if ("silent".equals(t.error)) {   // 소리가 0만 들어온다: 폰이 막은 것(조용한 것과 다르다). 두 번 이어지면 정중히 끊는다
            AiCall.put(s.diag, "mic", "silent");
            if (++s.silentTurns >= 2) {
                s.say("죄송해요, 지금은 말씀을 들을 수가 없어요. 전화 왔었다고 전해 드릴게요.", "bye_none", () -> s.hangUp("마이크에 소리가 안 들어옴"));
                return;
            }
        } else {
            s.silentTurns = 0;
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
        if (s.ownerSoonPending) {   // 내가 알림에서 '곧 전화한다고 전하기'를 골랐다: 이번 대답 대신 그 말을 하고 끊는다
            s.ownerSoonPending = false;
            if (r != null) s.brain.dropAi(r.say);   // 하지 않을 대답은 기록에서 뺀다
            r = s.brain.ownerSoon();
        }
        if (s.brain.urgent && !s.urgentSent && !s.practice) {
            s.urgentSent = true;
            if (s.brain.money) notifyNow(NOTI_URGENT, CH_URGENT, "급하다며 돈 얘기를 해요 · " + s.who(), "꼭 직접 확인하세요. — " + s.brain.summary(), false, false);
            else notifyNow(NOTI_URGENT, CH_URGENT, "급한 전화예요 · " + s.who(), s.brain.summary(), false, false);
        }
        final CallBrain.Reply reply = r;
        // 상대가 AI 목소리를 못 듣는 것 같다: 처음부터 "여보세요"·"안 들려요"만 두 번 → 더 말해 봐야 안 들리니 바로 끊는다(기록에 남긴다)
        if (!s.practice && !s.brain.isRecordMode()) {
            boolean hello = "hello".equals(reply.kind) || "hello2".equals(reply.kind) || "repeat".equals(reply.kind);
            boolean noWords = "silence".equals(reply.kind) || "again".equals(reply.kind);   // 말이 없었거나 못 알아들음: 어느 쪽도 아니다
            if (hello && !s.contentSeen) s.cantHear++;
            else if (!hello && !noWords) s.contentSeen = true;   // "네"라도 대꾸했으면 AI 목소리가 들린 것
            if (s.cantHear >= 2 && !s.contentSeen) {
                AiCall.put(s.diag, "uplink", "fail");
                s.hangUp("상대가 AI 목소리를 못 듣는 것 같음");
                return;
            }
        }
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
            NotificationChannel c = new NotificationChannel(CH_LIVE, "AI 전화 비서 · 통화 중 (소리 없음)", NotificationManager.IMPORTANCE_LOW);
            c.setSound(null, null);
            c.enableVibration(false);
            c.setShowBadge(false);
            NotificationChannel d = new NotificationChannel(CH_QUIET, "AI 전화 비서 · 광고 전화 기록 (소리 없음)", NotificationManager.IMPORTANCE_LOW);
            d.setSound(null, null);
            d.enableVibration(false);
            nm.createNotificationChannel(a);
            nm.createNotificationChannel(b);
            nm.createNotificationChannel(c);
            nm.createNotificationChannel(d);
        } catch (Exception e) { /* 알림 없이도 동작 */ }
    }

    private void notifyNow(int id, String channel, String title, String text, boolean ongoing, boolean stopAction) {
        notifyNow(id, channel, title, text, ongoing, stopAction ? ACT_STOP | ACT_SOON : 0, null);
    }

    private void notifyNow(int id, String channel, String title, String text, boolean ongoing, int actions, String dial) {
        try {
            Notification n = buildNoti(id, channel, title, text, ongoing, actions, dial);
            NotificationManager nm = getSystemService(NotificationManager.class);
            if (nm != null) nm.notify(id, n);
        } catch (Exception e) { /* 알림 권한이 없으면 화면 기록으로만 */ }
    }

    private Notification buildNoti(int id, String channel, String title, String text, boolean ongoing, boolean stopAction) {
        return buildNoti(id, channel, title, text, ongoing, stopAction ? ACT_STOP | ACT_SOON : 0, null);
    }

    private Notification buildNoti(int id, String channel, String title, String text, boolean ongoing, int actions, String dial) {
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
        if ((actions & ACT_STOP) != 0) {
            Intent stop = new Intent(this, StopReceiver.class).setAction(ACTION_STOP);
            PendingIntent sp = PendingIntent.getBroadcast(this, 1, stop, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
            b.addAction(new Notification.Action.Builder(Icon.createWithResource(this, android.R.drawable.ic_menu_call), "AI 멈추고 내가 통화", sp).build());
        }
        if ((actions & ACT_SOON) != 0) {   // 회의 중에 한 번 눌러 "곧 전화드린대요"라고 전하고 끊게
            Intent soon = new Intent(this, StopReceiver.class).setAction(ACTION_SOON);
            PendingIntent pp = PendingIntent.getBroadcast(this, 2, soon, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
            b.addAction(new Notification.Action.Builder(Icon.createWithResource(this, android.R.drawable.ic_menu_send), "곧 전화한다고 전하기", pp).build());
        }
        if (dial != null && !dial.trim().isEmpty()) {   // 끝난 전화: 바로 되걸거나 문자 보내기(전화 앱·문자 앱이 열리고, 누르기 전까지 걸리지 않는다)
            String n = dial.trim();
            Intent call = new Intent(Intent.ACTION_DIAL, Uri.parse("tel:" + Uri.encode(n))).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            PendingIntent cp = PendingIntent.getActivity(this, 3, call, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
            b.addAction(new Notification.Action.Builder(Icon.createWithResource(this, android.R.drawable.ic_menu_call), "전화 걸기", cp).build());
            Intent sms = new Intent(Intent.ACTION_SENDTO, Uri.parse("smsto:" + Uri.encode(n))).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            PendingIntent mp = PendingIntent.getActivity(this, 4, sms, PendingIntent.FLAG_IMMUTABLE | PendingIntent.FLAG_UPDATE_CURRENT);
            b.addAction(new Notification.Action.Builder(Icon.createWithResource(this, android.R.drawable.sym_action_chat), "문자 보내기", mp).build());
        }
        return b.build();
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
