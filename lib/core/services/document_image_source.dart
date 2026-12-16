import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

/// An image chosen for a verification document or selfie.
class PickedImage {
  const PickedImage({
    required this.bytes,
    required this.extension,
    required this.name,
  });

  final Uint8List bytes;

  /// Lower-case, without the dot: `png`, `jpg` or `webp`.
  final String extension;
  final String name;

  String get contentType => switch (extension) {
    'jpg' || 'jpeg' => 'image/jpeg',
    'webp' => 'image/webp',
    _ => 'image/png',
  };
}

enum ImageOrigin { sample, gallery, camera }

/// Where verification images come from. In the demo profile they are bundled
/// sample images (documents are dummy images, a stated limitation); in the live
/// profile the mechanic picks from the gallery or camera.
abstract interface class DocumentImageSource {
  /// Which origins this source offers, in display order.
  List<ImageOrigin> get origins;

  /// Returns null when the user cancels.
  Future<PickedImage?> pick(ImageOrigin origin, {bool selfie = false});
}

const sampleDocumentAsset = 'assets/images/sample_document.png';
const sampleSelfieAsset = 'assets/images/sample_selfie.png';

/// Demo profile: always the bundled sample image, never the camera.
class SimulatedDocumentImageSource implements DocumentImageSource {
  const SimulatedDocumentImageSource({this._bundle});

  final AssetBundle? _bundle;

  @override
  List<ImageOrigin> get origins => const [ImageOrigin.sample];

  @override
  Future<PickedImage?> pick(ImageOrigin origin, {bool selfie = false}) async {
    final asset = selfie ? sampleSelfieAsset : sampleDocumentAsset;
    final data = await (_bundle ?? rootBundle).load(asset);
    return PickedImage(
      bytes: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      extension: 'png',
      name: selfie ? 'sample_selfie.png' : 'sample_document.png',
    );
  }
}

/// Live profile: the gallery, the camera, and the sample as a fallback.
class LiveDocumentImageSource implements DocumentImageSource {
  LiveDocumentImageSource({ImagePicker? picker})
    : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  List<ImageOrigin> get origins => const [
    ImageOrigin.gallery,
    ImageOrigin.camera,
    ImageOrigin.sample,
  ];

  @override
  Future<PickedImage?> pick(ImageOrigin origin, {bool selfie = false}) async {
    if (origin == ImageOrigin.sample) {
      return const SimulatedDocumentImageSource().pick(origin, selfie: selfie);
    }
    return pickDeviceImage(_picker, origin, selfie: selfie);
  }
}

/// Gallery or camera through `image_picker`; null when the user cancels. Shared
/// by the document source and the request photo picker.
Future<PickedImage?> pickDeviceImage(
  ImagePicker picker,
  ImageOrigin origin, {
  bool selfie = false,
}) async {
  final file = await picker.pickImage(
    source: origin == ImageOrigin.camera
        ? ImageSource.camera
        : ImageSource.gallery,
    maxWidth: 1600,
    imageQuality: 85,
    preferredCameraDevice: selfie ? CameraDevice.front : CameraDevice.rear,
  );
  if (file == null) return null;
  final dot = file.name.lastIndexOf('.');
  final ext = dot < 0 ? 'jpg' : file.name.substring(dot + 1).toLowerCase();
  return PickedImage(
    bytes: await file.readAsBytes(),
    extension: const {'jpg', 'jpeg', 'png', 'webp'}.contains(ext)
        ? (ext == 'jpeg' ? 'jpg' : ext)
        : 'jpg',
    name: file.name,
  );
}
