import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/models/avatar.dart';
import '../../shared/widgets/onboarding_scaffold.dart';
import 'onboarding_controller.dart';

/// RF-A03 / RF-A04: passengers pick a predefined avatar and an alias.
/// With [editing] it is "Editar perfil" from the menu instead of the last
/// onboarding step.
class AvatarScreen extends ConsumerStatefulWidget {
  const AvatarScreen({super.key, this.editing = false});

  final bool editing;

  @override
  ConsumerState<AvatarScreen> createState() => _AvatarScreenState();
}

class _AvatarScreenState extends ConsumerState<AvatarScreen> {
  late final _alias = TextEditingController(
    text: ref.read(onboardingProvider).alias,
  );

  /// While editing, the avatar changes only when the passenger saves.
  late String _avatarId = ref.read(onboardingProvider).avatarId;
  String? _aliasError;

  @override
  void dispose() {
    _alias.dispose();
    super.dispose();
  }

  void _continue() {
    final error = validateAlias(_alias.text);
    setState(() => _aliasError = error);
    if (error != null) return;
    final profile = ref.read(onboardingProvider.notifier);
    profile.chooseAvatar(_avatarId);
    profile.setAlias(_alias.text);
    if (widget.editing) {
      context.pop();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Perfil actualizado')));
    } else {
      context.go('/pasajero');
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final selectedId = _avatarId;
    final selected = avatarById(selectedId);

    return OnboardingScaffold(
      step: widget.editing ? null : 3,
      showLogo: !widget.editing,
      action: FilledButton(
        onPressed: _continue,
        child: Text(widget.editing ? 'Guardar' : 'Continuar'),
      ),
      children: [
        Text(
          widget.editing ? 'Editar perfil' : 'Elige tu avatar',
          style: text.headlineLarge,
        ),
        const SizedBox(height: 8),
        Text(
          'Así te verán los conductores. Por tu privacidad, en MotoYa no se suben fotos de pasajeros.',
          style: text.bodyLarge?.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: 20),
        GridView.count(
          crossAxisCount: 4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          children: [
            for (final avatar in avatars)
              _AvatarTile(
                avatar: avatar,
                selected: avatar.id == selectedId,
                onTap: () => setState(() => _avatarId = avatar.id),
              ),
          ],
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _alias,
          maxLength: 20,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: 'Alias',
            hintText: 'Ej. Juan de Huamanga',
            helperText: 'Este nombre verán los conductores al negociar',
            errorText: _aliasError,
          ),
          onChanged: (_) => setState(() => _aliasError = null),
          onSubmitted: (_) => _continue(),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              AvatarCircle(avatar: selected, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Vista del conductor', style: text.bodySmall),
                    ListenableBuilder(
                      listenable: _alias,
                      builder: (context, _) => Text(
                        _alias.text.trim().isEmpty
                            ? 'Tu alias'
                            : _alias.text.trim(),
                        style: text.titleLarge,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text('Nuevo', style: text.labelMedium),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AvatarTile extends StatelessWidget {
  const _AvatarTile({
    required this.avatar,
    required this.selected,
    required this.onTap,
  });

  final Avatar avatar;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: avatar.label,
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppColors.action : AppColors.border,
              width: selected ? 2.5 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Center(
              child: LayoutBuilder(
                builder: (context, c) =>
                    AvatarCircle(avatar: avatar, size: c.maxWidth * 0.72),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
