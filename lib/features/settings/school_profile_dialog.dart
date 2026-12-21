import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../../core/school_profile.dart';
import '../../widgets/school_profile_fields.dart';

class SchoolProfileDialog extends StatefulWidget {
  const SchoolProfileDialog({super.key, required this.initial});

  final SchoolProfile initial;

  @override
  State<SchoolProfileDialog> createState() => _SchoolProfileDialogState();
}

class _SchoolProfileDialogState extends State<SchoolProfileDialog> {
  final form = GlobalKey<FormState>();
  late SchoolProfile details = widget.initial;
  late String? logo = widget.initial.logo;
  bool logoChanged = false;
  bool loading = false;
  String? error;

  Future<void> chooseLogo() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(
            label: 'PNG or JPEG image',
            extensions: ['png', 'jpg', 'jpeg'],
            mimeTypes: ['image/png', 'image/jpeg'],
            uniformTypeIdentifiers: ['public.png', 'public.jpeg'],
          ),
        ],
      );
      if (file == null) return;
      if (await file.length() > 10 * 1024 * 1024) {
        throw const FormatException('Choose an image smaller than 10 MB.');
      }
      final bytes = await file.readAsBytes();
      if (!SchoolProfile.isLogoImage(bytes)) {
        throw const FormatException('Choose a valid PNG or JPEG image.');
      }

      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          final scale = math.min(
            1.0,
            224 / math.max(descriptor.width, descriptor.height),
          );
          final codec = await descriptor.instantiateCodec(
            targetWidth: math.max(1, (descriptor.width * scale).round()),
            targetHeight: math.max(1, (descriptor.height * scale).round()),
          );
          try {
            final frame = await codec.getNextFrame();
            try {
              final png = await frame.image.toByteData(
                format: ui.ImageByteFormat.png,
              );
              if (png == null ||
                  png.lengthInBytes > SchoolProfile.maxLogoBytes) {
                throw const FormatException('This logo could not be saved.');
              }
              final encoded = base64Encode(
                png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
              );
              if (mounted)
                setState(() {
                  logo = encoded;
                  logoChanged = true;
                });
            } finally {
              frame.image.dispose();
            }
          } finally {
            codec.dispose();
          }
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is FormatException
              ? e.message
              : 'The image could not be opened. Try another PNG or JPEG.',
        );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void save() {
    if (!form.currentState!.validate()) return;
    form.currentState!.save();
    Navigator.pop(context, (
      SchoolProfile(
        name: details.name,
        address: details.address,
        phone: details.phone,
        email: details.email,
        logo: logo,
      ),
      logoChanged,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final bytes = SchoolProfile(name: '', logo: logo).logoBytes;
    return AlertDialog(
      title: const Text('School details and logo'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SchoolProfileFields(
                  initial: widget.initial,
                  onSaved: (profile) => details = profile,
                ),
                const SizedBox(height: 16),
                if (bytes != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Image.memory(
                      bytes,
                      width: 84,
                      height: 84,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) =>
                          const Icon(Icons.school, size: 60),
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: loading ? null : chooseLogo,
                      icon: const Icon(Icons.file_upload_outlined),
                      label: Text(
                        bytes == null ? 'Upload logo' : 'Replace logo',
                      ),
                    ),
                    if (bytes != null)
                      TextButton(
                        onPressed: loading
                            ? null
                            : () => setState(() {
                                logo = null;
                                logoChanged = true;
                                error = null;
                              }),
                        child: const Text('Remove logo'),
                      ),
                  ],
                ),
                if (loading) const LinearProgressIndicator(),
                if (error != null)
                  Text(
                    error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: loading ? null : save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
