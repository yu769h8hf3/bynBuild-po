import 'dart:io';
import 'dart:ui' as ui;
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:path_provider/path_provider.dart';
import '../models/filters.dart';
import '../painters/face_filter_painter.dart';
import 'preview_screen.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen>
    with WidgetsBindingObserver {
  List<CameraDescription> _cameras = [];
  CameraController? _controller;
  int _selectedCameraIndex = 0;
  bool _isInitializing = true;
  bool _isCapturing = false;
  bool _showShutterFlash = false;
  String? _errorMessage;
  String? _streamWarning;

  FlashMode _flashMode = FlashMode.off;

  // Filters
  int _selectedFaceFilterIndex = 1; // Default to dog AR filter
  int _selectedColorFilterIndex = 0;
  bool _showColorTab = false;

  // Face detection
  late final FaceDetector _liveFaceDetector;
  late final FaceDetector _captureFaceDetector;
  bool _isProcessingFrame = false;
  List<Face> _faces = [];
  Size _imageSize = Size.zero;
  InputImageRotation _imageRotation = InputImageRotation.rotation0deg;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _liveFaceDetector = FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.fast,
        enableLandmarks: true,
        enableTracking: true,
        minFaceSize: 0.12,
      ),
    );
    _captureFaceDetector = FaceDetector(
      options: FaceDetectorOptions(
        performanceMode: FaceDetectorMode.accurate,
        enableLandmarks: true,
        minFaceSize: 0.1,
      ),
    );
    _setupCameras();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposeController();
    _liveFaceDetector.close();
    _captureFaceDetector.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _disposeController();
    } else if (state == AppLifecycleState.resumed) {
      if (_cameras.isNotEmpty) {
        _initController(_cameras[_selectedCameraIndex]);
      }
    }
  }

  Future<void> _setupCameras() async {
    setState(() {
      _isInitializing = true;
      _errorMessage = null;
      _streamWarning = null;
    });

    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        setState(() {
          _isInitializing = false;
          _errorMessage = 'لم يتم العثور على كاميرا في هذا الجهاز.';
        });
        return;
      }

      // Prefer front camera for Snapchat-style experience
      final frontIdx = _cameras.indexWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
      );
      _selectedCameraIndex = frontIdx >= 0 ? frontIdx : 0;
      await _initController(_cameras[_selectedCameraIndex]);
    } on CameraException catch (e) {
      _handleCameraError(e);
    } catch (_) {
      setState(() {
        _isInitializing = false;
        _errorMessage = 'تعذر تشغيل الكاميرا، يرجى المحاولة مرة أخرى.';
      });
    }
  }

  Future<void> _disposeController() async {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      try {
        if (controller.value.isStreamingImages) {
          await controller.stopImageStream();
        }
      } catch (_) {}
      try {
        await controller.dispose();
      } catch (_) {}
    }
  }

  Future<void> _initController(CameraDescription description) async {
    await _disposeController();
    if (!mounted) return;

    setState(() {
      _isInitializing = true;
      _errorMessage = null;
      _streamWarning = null;
      _faces = [];
    });

    final controller = CameraController(
      description,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid
          ? ImageFormatGroup.nv21
          : ImageFormatGroup.bgra8888,
    );

    try {
      await controller.initialize();
      try {
        await controller.setFlashMode(_flashMode);
      } catch (_) {}

      if (!mounted) {
        await controller.dispose();
        return;
      }

      _controller = controller;
      setState(() => _isInitializing = false);
      await _startImageStreamIfNeeded(controller);
    } on CameraException catch (e) {
      await controller.dispose();
      _handleCameraError(e);
    } catch (_) {
      await controller.dispose();
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage = 'تعذر تهيئة الكاميرا.';
      });
    }
  }

  Future<void> _startImageStreamIfNeeded(CameraController controller) async {
    try {
      if (!controller.value.isInitialized ||
          controller.value.isStreamingImages) {
        return;
      }
      await controller.startImageStream(_processCameraImage);
    } catch (_) {
      if (mounted) {
        setState(() {
          _streamWarning = 'تعذر تشغيل بث تتبع الوجه على هذا الجهاز';
        });
      }
    }
  }

  void _handleCameraError(CameraException e) {
    if (!mounted) return;
    String msg = 'تعذر تشغيل الكاميرا.';
    if (e.code == 'CameraAccessDenied' ||
        e.code == 'CameraAccessDeniedWithoutPrompt') {
      msg = 'تم رفض إذن الكاميرا.\nيرجى السماح بالوصول إلى الكاميرا من الإعدادات ثم المحاولة مجددًا.';
    } else if (e.code == 'CameraAccessRestricted') {
      msg = 'الوصول إلى الكاميرا مقيّد على هذا الجهاز.';
    }
    setState(() {
      _isInitializing = false;
      _errorMessage = msg;
    });
  }

  Future<void> _processCameraImage(CameraImage image) async {
    if (_isProcessingFrame || _isCapturing || !mounted) return;
    final activeFaceFilter = faceFilterPresets[_selectedFaceFilterIndex].type;
    if (activeFaceFilter == FaceFilterType.none) {
      if (_faces.isNotEmpty) {
        setState(() => _faces = []);
      }
      return;
    }

    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    _isProcessingFrame = true;
    try {
      final inputImage = _inputImageFromCameraImage(image, controller);
      if (inputImage == null) return;

      final faces = await _liveFaceDetector.processImage(inputImage);
      if (!mounted) return;

      setState(() {
        _streamWarning = null;
        _faces = faces;
        _imageSize = Size(image.width.toDouble(), image.height.toDouble());
        _imageRotation = inputImage.metadata?.rotation ??
            InputImageRotation.rotation0deg;
      });
    } catch (e) {
      if (mounted && _streamWarning == null) {
        final msg = e.toString();
        final shortMsg = msg.length > 60 ? '${msg.substring(0, 60)}...' : msg;
        setState(() {
          _streamWarning = 'خطأ: $shortMsg';
        });
      }
    } finally {
      _isProcessingFrame = false;
    }
  }

  /// Converts Android CameraImage (both 1-plane NV21 and 3-plane YUV_420_888
  /// returned by camera_android_camerax) to an NV21 byte buffer for ML Kit.
  Uint8List _convertToNv21(CameraImage image) {
    final int width = image.width;
    final int height = image.height;

    if (image.planes.length == 1) {
      final plane = image.planes[0];
      if (plane.bytesPerRow == width) {
        return plane.bytes;
      }
      // Strip row padding if any
      final nv21 = Uint8List(width * height + (width * height ~/ 2));
      int dstIndex = 0;
      for (int row = 0; row < height; row++) {
        final srcStart = row * plane.bytesPerRow;
        if (srcStart + width <= plane.bytes.length) {
          nv21.setRange(dstIndex, dstIndex + width, plane.bytes, srcStart);
        }
        dstIndex += width;
      }
      final uvStart = height * plane.bytesPerRow;
      final uvRows = height ~/ 2;
      for (int row = 0; row < uvRows; row++) {
        final srcStart = uvStart + row * plane.bytesPerRow;
        if (srcStart + width <= plane.bytes.length) {
          nv21.setRange(dstIndex, dstIndex + width, plane.bytes, srcStart);
        }
        dstIndex += width;
      }
      return nv21;
    }

    // 2-plane semi-planar Y + UV
    if (image.planes.length == 2) {
      final yPlane = image.planes[0];
      final uvPlane = image.planes[1];
      final nv21 = Uint8List(width * height + (width * height ~/ 2));
      int dst = 0;
      for (int row = 0; row < height; row++) {
        final s = row * yPlane.bytesPerRow;
        if (s + width <= yPlane.bytes.length) {
          nv21.setRange(dst, dst + width, yPlane.bytes, s);
        }
        dst += width;
      }
      final uvRows = height ~/ 2;
      for (int row = 0; row < uvRows; row++) {
        final s = row * uvPlane.bytesPerRow;
        if (s + width <= uvPlane.bytes.length) {
          nv21.setRange(dst, dst + width, uvPlane.bytes, s);
        }
        dst += width;
      }
      return nv21;
    }

    // 3-plane YUV_420_888 -> NV21 (Y plane followed by interleaved V, U)
    final yPlane = image.planes[0];
    final uPlane = image.planes[1];
    final vPlane = image.planes[2];

    final int ySize = width * height;
    final int uvSize = ySize ~/ 2;
    final nv21 = Uint8List(ySize + uvSize);

    // Copy Y plane
    int dst = 0;
    final int yRowStride = yPlane.bytesPerRow;
    final int yPixelStride = yPlane.bytesPerPixel ?? 1;
    final Uint8List yBytes = yPlane.bytes;
    for (int row = 0; row < height; row++) {
      final int rowOffset = row * yRowStride;
      if (yPixelStride == 1 && rowOffset + width <= yBytes.length) {
        nv21.setRange(dst, dst + width, yBytes, rowOffset);
        dst += width;
      } else {
        for (int col = 0; col < width; col++) {
          final idx = rowOffset + col * yPixelStride;
          nv21[dst++] = idx < yBytes.length ? yBytes[idx] : 0;
        }
      }
    }

    // Interleave V and U planes (NV21 order is V then U)
    final int uvHeight = height ~/ 2;
    final int uvWidth = width ~/ 2;
    final int uRowStride = uPlane.bytesPerRow;
    final int vRowStride = vPlane.bytesPerRow;
    final int uPixelStride = uPlane.bytesPerPixel ?? 1;
    final int vPixelStride = vPlane.bytesPerPixel ?? 1;
    final Uint8List uBytes = uPlane.bytes;
    final Uint8List vBytes = vPlane.bytes;

    for (int row = 0; row < uvHeight; row++) {
      final int uRowOffset = row * uRowStride;
      final int vRowOffset = row * vRowStride;
      for (int col = 0; col < uvWidth; col++) {
        final int vIdx = vRowOffset + col * vPixelStride;
        final int uIdx = uRowOffset + col * uPixelStride;
        nv21[dst++] = vIdx < vBytes.length ? vBytes[vIdx] : 128;
        nv21[dst++] = uIdx < uBytes.length ? uBytes[uIdx] : 128;
      }
    }

    return nv21;
  }

  InputImage? _inputImageFromCameraImage(
    CameraImage image,
    CameraController controller,
  ) {
    final camera = controller.description;
    final sensorOrientation = camera.sensorOrientation;
    InputImageRotation? rotation;

    if (Platform.isAndroid) {
      final rotationCompensation = switch (controller.value.deviceOrientation) {
        DeviceOrientation.portraitUp => 0,
        DeviceOrientation.landscapeLeft => 90,
        DeviceOrientation.portraitDown => 180,
        DeviceOrientation.landscapeRight => 270,
      };
      if (camera.lensDirection == CameraLensDirection.front) {
        rotation = InputImageRotationValue.fromRawValue(
          (sensorOrientation + rotationCompensation) % 360,
        );
      } else {
        rotation = InputImageRotationValue.fromRawValue(
          (sensorOrientation - rotationCompensation + 360) % 360,
        );
      }
      if (rotation == null) return null;

      final bytes = _convertToNv21(image);
      return InputImage.fromBytes(
        bytes: bytes,
        metadata: InputImageMetadata(
          size: Size(image.width.toDouble(), image.height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: image.width,
        ),
      );
    }

    rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;

    final WriteBuffer allBytes = WriteBuffer();
    for (final plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }

    return InputImage.fromBytes(
      bytes: allBytes.done().buffer.asUint8List(),
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
  }

  Future<void> _switchCamera() async {
    if (_cameras.length < 2 || _isInitializing || _isCapturing) return;
    _selectedCameraIndex = (_selectedCameraIndex + 1) % _cameras.length;
    await _initController(_cameras[_selectedCameraIndex]);
  }

  Future<void> _cycleFlash() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final nextMode = switch (_flashMode) {
      FlashMode.off => FlashMode.auto,
      FlashMode.auto => FlashMode.always,
      FlashMode.always => FlashMode.off,
      FlashMode.torch => FlashMode.off,
    };
    try {
      await controller.setFlashMode(nextMode);
      setState(() => _flashMode = nextMode);
    } catch (_) {}
  }

  IconData get _flashIcon => switch (_flashMode) {
        FlashMode.auto => Icons.flash_auto_rounded,
        FlashMode.always => Icons.flash_on_rounded,
        FlashMode.torch => Icons.highlight_rounded,
        FlashMode.off => Icons.flash_off_rounded,
      };

  Future<void> _capturePhoto() async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isCapturing) {
      return;
    }

    setState(() {
      _isCapturing = true;
      _showShutterFlash = true;
    });

    Future.delayed(const Duration(milliseconds: 140), () {
      if (mounted) setState(() => _showShutterFlash = false);
    });

    final isFront =
        controller.description.lensDirection == CameraLensDirection.front;
    final facePreset = faceFilterPresets[_selectedFaceFilterIndex];
    final colorPreset = colorFilterPresets[_selectedColorFilterIndex];

    try {
      if (controller.value.isStreamingImages) {
        await controller.stopImageStream();
      }

      final XFile photo = await controller.takePicture();
      final Uint8List rawBytes = await photo.readAsBytes();

      final Uint8List finalBytes = await _compositePhoto(
        rawBytes: rawBytes,
        mirrorFront: isFront,
        colorMatrix: colorPreset.matrix,
        faceFilter: facePreset.type,
      );

      if (!mounted) return;

      final labelParts = <String>[
        if (facePreset.type != FaceFilterType.none) facePreset.name,
        if (colorPreset.id != 'normal') colorPreset.name,
      ];

      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PreviewScreen(
            imageBytes: finalBytes,
            filterLabel: labelParts.join(' • '),
          ),
        ),
      );

      if (mounted && _controller != null && _controller!.value.isInitialized) {
        await _startImageStreamIfNeeded(_controller!);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'تعذر التقاط الصورة، حاول مرة أخرى.',
              textAlign: TextAlign.center,
            ),
            backgroundColor: Colors.redAccent,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        );
        if (_controller != null && _controller!.value.isInitialized) {
          await _startImageStreamIfNeeded(_controller!);
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isCapturing = false);
      }
    }
  }

  Future<Uint8List> _compositePhoto({
    required Uint8List rawBytes,
    required bool mirrorFront,
    required List<double>? colorMatrix,
    required FaceFilterType faceFilter,
  }) async {
    final codec = await ui.instantiateImageCodec(rawBytes);
    final frame = await codec.getNextFrame();
    final ui.Image src = frame.image;
    final double w = src.width.toDouble();
    final double h = src.height.toDouble();

    // Step 1: Apply mirror (for front camera) and color filter matrix
    final baseRecorder = ui.PictureRecorder();
    final baseCanvas = Canvas(baseRecorder, Rect.fromLTWH(0, 0, w, h));

    if (mirrorFront) {
      baseCanvas.translate(w, 0);
      baseCanvas.scale(-1, 1);
    }

    final paint = Paint();
    if (colorMatrix != null) {
      paint.colorFilter = ColorFilter.matrix(colorMatrix);
    }
    baseCanvas.drawImage(src, Offset.zero, paint);

    final baseImage =
        await baseRecorder.endRecording().toImage(src.width, src.height);
    src.dispose();

    if (faceFilter == FaceFilterType.none) {
      final bytes =
          await baseImage.toByteData(format: ui.ImageByteFormat.png);
      baseImage.dispose();
      return bytes?.buffer.asUint8List() ?? rawBytes;
    }

    // Step 2: Run accurate face detection on the upright, already-mirrored image
    final tempDir = await getTemporaryDirectory();
    final tempFile = File(
      '${tempDir.path}/tmp_snap_${DateTime.now().millisecondsSinceEpoch}.png',
    );
    List<Face> detectedFaces = [];
    try {
      final pngBytes =
          await baseImage.toByteData(format: ui.ImageByteFormat.png);
      if (pngBytes != null) {
        await tempFile.writeAsBytes(pngBytes.buffer.asUint8List());
        final inputImage = InputImage.fromFilePath(tempFile.path);
        detectedFaces = await _captureFaceDetector.processImage(inputImage);
      }
    } catch (_) {
      detectedFaces = [];
    } finally {
      if (await tempFile.exists()) {
        await tempFile.delete();
      }
    }

    // Step 3: Draw AR stickers on top
    final finalRecorder = ui.PictureRecorder();
    final finalCanvas = Canvas(finalRecorder, Rect.fromLTWH(0, 0, w, h));
    finalCanvas.drawImage(baseImage, Offset.zero, Paint());

    for (final face in detectedFaces) {
      FaceFilterPainter.paintSingleFace(
        canvas: finalCanvas,
        canvasSize: Size(w, h),
        face: face,
        imageSize: Size(w, h),
        rotation: InputImageRotation.rotation0deg,
        mirror: false,
        filterType: faceFilter,
        coverFit: false,
      );
    }

    final finalImage = await finalRecorder
        .endRecording()
        .toImage(baseImage.width, baseImage.height);
    final finalBytes =
        await finalImage.toByteData(format: ui.ImageByteFormat.png);
    baseImage.dispose();
    finalImage.dispose();

    return finalBytes?.buffer.asUint8List() ?? rawBytes;
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final isFront = controller != null &&
        controller.description.lensDirection == CameraLensDirection.front;
    final colorPreset = colorFilterPresets[_selectedColorFilterIndex];
    final facePreset = faceFilterPresets[_selectedFaceFilterIndex];

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (_isInitializing)
            const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Color(0xFFFFFC00)),
                  SizedBox(height: 16),
                  Text(
                    'جارٍ تشغيل الكاميرا...',
                    style: TextStyle(color: Colors.white70, fontSize: 15),
                  ),
                ],
              ),
            )
          else if (_errorMessage != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.videocam_off_rounded,
                      size: 64,
                      color: Colors.white54,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton.icon(
                      onPressed: _setupCameras,
                      icon: const Icon(Icons.refresh_rounded, color: Colors.black),
                      label: const Text(
                        'إعادة المحاولة',
                        style: TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFFC00),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else if (controller != null && controller.value.isInitialized)
            LayoutBuilder(
              builder: (context, constraints) {
                final previewSize = controller.value.previewSize;
                Widget preview = CameraPreview(controller);

                if (previewSize != null) {
                  preview = FittedBox(
                    fit: BoxFit.cover,
                    child: SizedBox(
                      width: previewSize.height,
                      height: previewSize.width,
                      child: preview,
                    ),
                  );
                }

                if (colorPreset.matrix != null) {
                  preview = ColorFiltered(
                    colorFilter: ColorFilter.matrix(colorPreset.matrix!),
                    child: preview,
                  );
                }

                return Stack(
                  fit: StackFit.expand,
                  children: [
                    preview,
                    IgnorePointer(
                      child: CustomPaint(
                        size: Size(constraints.maxWidth, constraints.maxHeight),
                        painter: FaceFilterPainter(
                          faces: _faces,
                          imageSize: _imageSize,
                          rotation: _imageRotation,
                          mirror: isFront,
                          filterType: facePreset.type,
                          coverFit: true,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),

          if (_showShutterFlash)
            IgnorePointer(
              child: Container(color: Colors.white.withValues(alpha: 0.78)),
            ),

          // Top toolbar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 10,
                left: 16,
                right: 16,
                bottom: 18,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black54, Colors.transparent],
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black38,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFFFFFC00),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'سناب كام',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  _TopIconButton(
                    icon: _flashIcon,
                    onTap: _cycleFlash,
                    tooltip: 'الفلاش',
                  ),
                  const SizedBox(width: 10),
                  if (_cameras.length >= 2)
                    _TopIconButton(
                      icon: Icons.flip_camera_android_rounded,
                      onTap: _switchCamera,
                      tooltip: 'تبديل الكاميرا',
                    ),
                ],
              ),
            ),
          ),

          // Face tracking status badge
          if (!_isInitializing &&
              _errorMessage == null &&
              facePreset.type != FaceFilterType.none)
            Positioned(
              top: MediaQuery.of(context).padding.top + 66,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _streamWarning != null
                          ? Colors.redAccent
                          : (_faces.isNotEmpty
                              ? Colors.greenAccent
                              : Colors.white24),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _streamWarning != null
                              ? Colors.redAccent
                              : (_faces.isNotEmpty
                                  ? Colors.greenAccent
                                  : const Color(0xFFFFFC00)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        _streamWarning ??
                            (_faces.isNotEmpty
                                ? 'فلتر ${facePreset.name} مفعّل'
                                : 'وجّه الكاميرا نحو الوجه لتطبيق الفلتر'),
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          // Bottom controls
          if (!_isInitializing && _errorMessage == null)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(context).padding.bottom + 18,
                  top: 18,
                ),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black87, Colors.transparent],
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Colors.black45,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _ModePill(
                            label: 'فلاتر الوجه',
                            selected: !_showColorTab,
                            onTap: () => setState(() => _showColorTab = false),
                          ),
                          _ModePill(
                            label: 'الألوان',
                            selected: _showColorTab,
                            onTap: () => setState(() => _showColorTab = true),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 82,
                      child: _showColorTab
                          ? _buildColorCarousel()
                          : _buildFaceCarousel(),
                    ),
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          const SizedBox(width: 48),
                          GestureDetector(
                            onTap: _isCapturing ? null : _capturePhoto,
                            child: AnimatedScale(
                              scale: _isCapturing ? 0.9 : 1.0,
                              duration: const Duration(milliseconds: 120),
                              child: Container(
                                width: 80,
                                height: 80,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: facePreset.type != FaceFilterType.none
                                        ? const Color(0xFFFFFC00)
                                        : Colors.white,
                                    width: 5,
                                  ),
                                ),
                                padding: const EdgeInsets.all(5),
                                child: Container(
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  child: _isCapturing
                                      ? const Center(
                                          child: SizedBox(
                                            width: 26,
                                            height: 26,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 3,
                                              color: Colors.black,
                                            ),
                                          ),
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: _cameras.length >= 2 ? _switchCamera : null,
                            icon: const Icon(
                              Icons.cameraswitch_rounded,
                              color: Colors.white,
                              size: 30,
                            ),
                            tooltip: 'تبديل الكاميرا',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFaceCarousel() {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: faceFilterPresets.length,
      separatorBuilder: (_, _) => const SizedBox(width: 14),
      itemBuilder: (context, index) {
        final preset = faceFilterPresets[index];
        final selected = index == _selectedFaceFilterIndex;
        return GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _selectedFaceFilterIndex = index);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: selected ? 58 : 50,
                height: selected ? 58 : 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected
                      ? preset.accentColor.withValues(alpha: 0.28)
                      : Colors.black45,
                  border: Border.all(
                    color: selected ? const Color(0xFFFFFC00) : Colors.white38,
                    width: selected ? 3 : 1.5,
                  ),
                ),
                child: Icon(
                  preset.icon,
                  color: selected ? preset.accentColor : Colors.white,
                  size: selected ? 28 : 24,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                preset.name,
                style: TextStyle(
                  color: selected ? const Color(0xFFFFFC00) : Colors.white70,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildColorCarousel() {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      itemCount: colorFilterPresets.length,
      separatorBuilder: (_, _) => const SizedBox(width: 14),
      itemBuilder: (context, index) {
        final preset = colorFilterPresets[index];
        final selected = index == _selectedColorFilterIndex;
        return GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _selectedColorFilterIndex = index);
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: selected ? 58 : 50,
                height: selected ? 58 : 50,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      preset.previewColor.withValues(alpha: 0.9),
                      preset.previewColor.withValues(alpha: 0.35),
                    ],
                  ),
                  border: Border.all(
                    color: selected ? const Color(0xFFFFFC00) : Colors.white38,
                    width: selected ? 3 : 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                preset.name,
                style: TextStyle(
                  color: selected ? const Color(0xFFFFFC00) : Colors.white70,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TopIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  const _TopIconButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black45,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
        ),
      ),
    );
  }
}

class _ModePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _ModePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFFFC00) : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black : Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
