Copy of paddle_ocr_native 0.1.1 (Apache-2.0, https://github.com/flespark/paddle_ocr_native), changed for Kaasi:

- The PP-OCRv6 models are not bundled. `init(modelDir:)` takes a folder holding det/inference.onnx,
  rec/inference.onnx and rec/inference.yml, which Kaasi downloads when the person turns bill scanning on.
- The SDK reads absolute model paths from disk (ORTSessionManager.readModelAsset, ModelConfig.parse).
- Android only: iOS, the example, tests and benchmarks were left out.
