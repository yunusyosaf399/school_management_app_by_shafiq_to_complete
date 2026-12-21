import 'package:flutter/material.dart';

import '../core/school_profile.dart';

class SchoolProfileFields extends StatelessWidget {
  const SchoolProfileFields({
    super.key,
    required this.initial,
    required this.onSaved,
    this.includeYear = false,
    this.enabled = true,
  });

  final SchoolProfile initial;
  final void Function(SchoolProfile) onSaved;
  final bool includeYear;
  final bool enabled;

  @override
  Widget build(BuildContext context) => FormField<SchoolProfile>(
    initialValue: initial,
    enabled: enabled,
    onSaved: (profile) => onSaved(profile!),
    builder: (field) {
      void change({
        String? name,
        String? address,
        String? phone,
        String? email,
        String? year,
      }) {
        final value = field.value!;
        field.didChange(
          SchoolProfile(
            name: name ?? value.name,
            address: address ?? value.address,
            phone: phone ?? value.phone,
            email: email ?? value.email,
            registrationYear: year ?? value.registrationYear,
          ),
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            initialValue: initial.name,
            enabled: enabled,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'School name',
              counterText: '',
            ),
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Enter the school name.' : null,
            onChanged: (value) => change(name: value.trim()),
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: initial.address,
            enabled: enabled,
            maxLength: 240,
            decoration: const InputDecoration(
              labelText: 'School address',
              counterText: '',
            ),
            onChanged: (value) => change(address: value.trim()),
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: initial.phone,
            enabled: enabled,
            maxLength: 50,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'School phone',
              counterText: '',
            ),
            onChanged: (value) => change(phone: value.trim()),
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: initial.email,
            enabled: enabled,
            maxLength: 160,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: const InputDecoration(
              labelText: 'School contact email',
              counterText: '',
            ),
            validator: (value) {
              final email = (value ?? '').trim();
              return email.isEmpty ||
                      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
                  ? null
                  : 'Enter a valid contact email.';
            },
            onChanged: (value) => change(email: value.trim()),
          ),
          if (includeYear) ...[
            const SizedBox(height: 12),
            TextFormField(
              initialValue: initial.registrationYear,
              enabled: enabled,
              maxLength: 9,
              decoration: const InputDecoration(
                labelText: 'First academic year',
                hintText: '2026-2027',
                counterText: '',
              ),
              validator: (value) =>
                  SchoolProfile.validAcademicYear((value ?? '').trim())
                  ? null
                  : 'Use consecutive years, for example 2026-2027.',
              onChanged: (value) => change(year: value.trim()),
            ),
          ],
        ],
      );
    },
  );
}
