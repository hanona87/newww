import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../ai/gallery_matcher.dart';
import '../data/gallery_repository.dart';
import '../models/gallery_entry.dart'
    show GalleryEmbedding, GalleryEntry, GalleryKind;
import '../services/speech_service.dart';
import 'app_strings.dart';
import 'app_theme.dart';

class EnrollmentPage extends StatefulWidget {
  const EnrollmentPage({
    required this.repository,
    required this.speech,
    required this.embedder,
    required this.languageCode,
    super.key,
  });

  final GalleryRepository repository;
  final SpeechService speech;
  final Embedder embedder;
  final String languageCode;

  @override
  State<EnrollmentPage> createState() => _EnrollmentPageState();
}

class _EnrollmentPageState extends State<EnrollmentPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameEnController = TextEditingController();
  final _nameArController = TextEditingController();
  final _picker = ImagePicker();
  GalleryKind _kind = GalleryKind.person;
  final List<Uint8List> _photos = [];
  bool _consent = false;
  bool _saving = false;
  String? _status;

  Future<void> _choosePhotos() async {
    try {
      final files = await _picker.pickMultiImage(
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (files.isEmpty) return;
      final bytes = await Future.wait(files.map((file) => file.readAsBytes()));
      if (mounted) {
        setState(() {
          _photos.addAll(bytes);
          _status = null;
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _status = 'Photo picker error: ${error.message}');
      }
    }
  }

  Future<void> _takePhoto() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (mounted) {
        setState(() {
          _photos.add(bytes);
          _status = null;
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() => _status = 'Camera permission/error: ${error.message}');
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_photos.isEmpty) {
      setState(() => _status = 'Choose a photo first.');
      return;
    }
    if (!_consent) {
      setState(() => _status = 'Consent is required before local enrollment.');
      return;
    }
    setState(() {
      _saving = true;
      _status = null;
    });
    final now = DateTime.now();
    final entry = GalleryEntry(
      id: now.microsecondsSinceEpoch.toString(),
      nameEn: _nameEnController.text.trim(),
      nameAr: _nameArController.text.trim(),
      kind: _kind,
      photos: List.unmodifiable(_photos),
      createdAt: now,
      consentAt: _consent ? now : null,
    );
    try {
      await widget.repository.saveEntry(entry);
      var embeddingStatus = 'Recognition model is not installed.';
      if (widget.embedder.isAvailable) {
        try {
          final vectors = await Future.wait(
            _photos.map(widget.embedder.embed),
          );
          for (var index = 0; index < vectors.length; index++) {
            await widget.repository.saveEmbedding(
              GalleryEmbedding(
                id: '${entry.id}:embedding:$index',
                entityId: entry.id,
                vector: vectors[index].toList(growable: false),
                modelId: widget.embedder.modelId,
                createdAt: now,
              ),
            );
          }
          embeddingStatus = 'Embeddings built locally.';
        } on StateError catch (error) {
          embeddingStatus = 'Photos saved locally; embedding failed: ${error.message}';
        } on FormatException catch (error) {
          embeddingStatus = 'Photos saved locally; embedding failed: ${error.message}';
        } on PlatformException catch (error) {
          embeddingStatus = 'Photos saved locally; embedding failed: ${error.message}';
        }
      }
      if (!mounted) return;
      setState(() {
        _status = _photos.length < 3
            ? 'Saved locally. Three or more varied photos are recommended. $embeddingStatus'
            : 'Saved locally. $embeddingStatus';
        _photos.clear();
        _consent = false;
        _nameEnController.clear();
        _nameArController.clear();
      });
      await widget.speech.speak(
        widget.languageCode == 'ar'
            ? 'تم حفظ الصور محليًا'
            : 'Enrollment saved locally',
        widget.languageCode,
      );
    } on ArgumentError catch (error) {
      if (mounted) setState(() => _status = error.message.toString());
    } on StateError catch (error) {
      if (mounted) setState(() => _status = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  void dispose() {
    _nameEnController.dispose();
    _nameArController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings(widget.languageCode);
    final isArabic = strings.isArabic;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        AppHeroHeader(
          title: strings.enroll,
          subtitle: isArabic
              ? 'تُحفظ الصور محليًا في قاعدة SQLite على هذا الجهاز.'
              : 'Photos are stored locally in this device’s SQLite database.',
          icon: Icons.person_add_alt_1_rounded,
        ),
        const SizedBox(height: 18),
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppSectionCard(
                title: isArabic ? 'بيانات الإدخال' : 'Entry details',
                icon: Icons.badge_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<GalleryKind>(
                      initialValue: _kind,
                      decoration: InputDecoration(
                        labelText: isArabic ? 'نوع الإدخال' : 'Entry type',
                      ),
                      items: [
                        DropdownMenuItem(
                          value: GalleryKind.person,
                          child: Text(strings.person),
                        ),
                        DropdownMenuItem(
                          value: GalleryKind.object,
                          child: Text(strings.object),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) setState(() => _kind = value);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _nameEnController,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'English name',
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? (isArabic
                                ? 'الاسم بالإنجليزية مطلوب'
                                : 'English name is required')
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _nameArController,
                      textDirection: TextDirection.rtl,
                      decoration: const InputDecoration(
                        labelText: 'الاسم بالعربية',
                      ),
                      validator: (value) => value == null || value.trim().isEmpty
                          ? 'الاسم بالعربية مطلوب'
                          : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              AppSectionCard(
                title: isArabic ? 'الصور والموافقة' : 'Photos & consent',
                icon: Icons.photo_camera_back_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_photos.isNotEmpty)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: SizedBox(
                          height: 140,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _photos.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 8),
                            itemBuilder: (context, index) => Image.memory(
                              _photos[index],
                              width: 140,
                              fit: BoxFit.cover,
                              semanticLabel:
                                  'Enrollment photo ${index + 1} of ${_photos.length}',
                            ),
                          ),
                        ),
                      )
                    else
                      Container(
                        height: 160,
                        decoration: BoxDecoration(
                          color: AppColors.lavenderCard,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Center(
                          child: Icon(
                            Icons.image_outlined,
                            size: 52,
                            color: AppColors.violet,
                          ),
                        ),
                      ),
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        '${_photos.length} photos selected; at least 3 varied photos are recommended.',
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12.5,
                          height: 1.35,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _choosePhotos,
                          icon: const Icon(Icons.photo_library_outlined),
                          label: Text(strings.pickPhotos),
                        ),
                        OutlinedButton.icon(
                          onPressed: _takePhoto,
                          icon: const Icon(Icons.camera_alt_outlined),
                          label: Text(strings.takePhoto),
                        ),
                      ],
                    ),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _consent,
                      onChanged: (value) =>
                          setState(() => _consent = value ?? false),
                      title: Text(
                        isArabic
                            ? 'أملك الإذن لتخزين الصور واستخدامها محليًا.'
                            : 'I have permission to store and use these images locally.',
                        style: const TextStyle(fontSize: 13.5, height: 1.3),
                      ),
                      controlAffinity: ListTileControlAffinity.leading,
                    ),
                    const SizedBox(height: 10),
                    GradientButton(
                      label: widget.embedder.isAvailable
                          ? strings.saveBuildEmbedding
                          : strings.save,
                      icon: Icons.save_outlined,
                      onPressed: _saving ? null : _save,
                    ),
                    if (_status != null) ...[
                      const SizedBox(height: 14),
                      Semantics(
                        liveRegion: true,
                        child: StatusPill(message: _status!),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
