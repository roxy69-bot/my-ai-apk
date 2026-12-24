#!/bin/bash
set -e
mkdir -p app/src/main/java/com/example/aiclassifier app/src/main/res/layout app/src/main/assets
cp model.tflite app/src/main/assets/model.tflite

cat > settings.gradle << 'EOF'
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
rootProject.name = "AIClassifier"
include ':app'
EOF

cat > build.gradle << 'EOF'
plugins {
id 'com.android.application' version '8.5.2' apply false
}
EOF

cat > gradle.properties << 'EOF'
org.gradle.jvmargs=-Xmx2048m
android.useAndroidX=true
EOF

cat > app/build.gradle << 'EOF'
plugins {
id 'com.android.application'
}
android {
namespace 'com.example.aiclassifier'
compileSdk 34
defaultConfig {
applicationId "com.example.aiclassifier"
minSdk 24
targetSdk 34
versionCode 1
versionName "1.0"
}
compileOptions {
sourceCompatibility JavaVersion.VERSION_17
targetCompatibility JavaVersion.VERSION_17
}
androidResources {
noCompress 'tflite'
}
}
dependencies {
implementation 'org.tensorflow:tensorflow-lite:2.14.0'
}
EOF

cat > app/src/main/AndroidManifest.xml << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
<application
android:allowBackup="true"
android:label="AI Классификатор"
android:theme="@android:style/Theme.Material.Light">
<activity android:name=".MainActivity" android:exported="true">
<intent-filter>
<action android:name="android.intent.action.MAIN" />
<category android:name="android.intent.category.LAUNCHER" />
</intent-filter>
</activity>
</application>
</manifest>
EOF

cat > app/src/main/res/layout/activity_main.xml << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
android:layout_width="match_parent"
android:layout_height="match_parent"
android:orientation="vertical"
android:gravity="center"
android:padding="16dp">

<ImageView
android:id="@+id/imageView"
android:layout_width="200dp"
android:layout_height="200dp"
android:scaleType="centerCrop"/>

<Button
android:id="@+id/btnPick"
android:layout_width="wrap_content"
android:layout_height="wrap_content"
android:text="Выбрать фото"/>

<TextView
android:id="@+id/textResult"
android:layout_width="wrap_content"
android:layout_height="wrap_content"
android:textSize="22sp"
android:layout_marginTop="16dp"
android:text="Результат:"/>
</LinearLayout>
EOF

cat > app/src/main/java/com/example/aiclassifier/MainActivity.java << 'EOF'
package com.example.aiclassifier;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Bitmap;
import android.net.Uri;
import android.os.Bundle;
import android.provider.MediaStore;
import android.widget.Button;
import android.widget.ImageView;
import android.widget.TextView;
import org.tensorflow.lite.Interpreter;
import java.io.IOException;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;

public class MainActivity extends Activity {
private Interpreter tflite;
private TextView textResult;
private ImageView imageView;

@Override
protected void onCreate(Bundle savedInstanceState) {
super.onCreate(savedInstanceState);
setContentView(R.layout.activity_main);

textResult = findViewById(R.id.textResult);
imageView = findViewById(R.id.imageView);
Button btnPick = findViewById(R.id.btnPick);

try {
InputStream is = getAssets().open("model.tflite");
byte[] bytes = new byte[is.available()];
is.read(bytes);
is.close();
ByteBuffer modelBuf = ByteBuffer.allocateDirect(bytes.length);
modelBuf.put(bytes);
modelBuf.rewind();
tflite = new Interpreter(modelBuf);
} catch (IOException e) {
textResult.setText("Ошибка модели: " + e.getMessage());
}

btnPick.setOnClickListener(v -> {
Intent intent = new Intent(Intent.ACTION_GET_CONTENT);
intent.setType("image/*");
startActivityForResult(intent, 100);
});
}

@Override
protected void onActivityResult(int requestCode, int resultCode, Intent data) {
super.onActivityResult(requestCode, resultCode, data);
if (requestCode == 100 && resultCode == RESULT_OK && data != null && data.getData() != null) {
Uri uri = data.getData();
try {
Bitmap bitmap = MediaStore.Images.Media.getBitmap(this.getContentResolver(), uri);
imageView.setImageBitmap(bitmap);
classify(bitmap);
} catch (IOException e) {
textResult.setText("Ошибка фото: " + e.getMessage());
}
}
}

private void classify(Bitmap bitmap) {
if (tflite == null) {
textResult.setText("Модель не загружена");
return;
}
Bitmap resized = Bitmap.createScaledBitmap(bitmap, 256, 256, true);
ByteBuffer input = ByteBuffer.allocateDirect(1 * 256 * 256 * 3 * 4);
input.order(ByteOrder.nativeOrder());

int[] pixels = new int[256 * 256];
resized.getPixels(pixels, 0, 256, 0, 0, 256, 256);
for (int pixel : pixels) {
input.putFloat((pixel >> 16) & 0xFF);
input.putFloat((pixel >> 8) & 0xFF);
input.putFloat(pixel & 0xFF);
}
input.rewind();

float[][] output = new float[1][3];
tflite.run(input, output);

String[] names = {"Птица", "Кот", "Собака"};
int best = 0;
for (int i = 1; i < 3; i++) {
if (output[0][i] > output[0][best]) best = i;
}
String res = names[best] + " (" + Math.round(output[0][best] * 100) + "%)";
textResult.setText(res);
}

@Override
protected void onDestroy() {
if (tflite != null) tflite.close();
super.onDestroy();
}
}
EOF

gradle :app:assembleDebug
