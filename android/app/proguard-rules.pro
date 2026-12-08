# ONNX Runtime and OpenCV call into Java from native code (PaddleOCR bill scanning).
-keep class ai.onnxruntime.** { *; }
-keep class org.opencv.** { *; }

# Room creates WorkManager's database by name.
-keep class * extends androidx.room.RoomDatabase { <init>(); }
# WorkManager creates workers by name.
-keep class * extends androidx.work.ListenableWorker { <init>(android.content.Context, androidx.work.WorkerParameters); }
