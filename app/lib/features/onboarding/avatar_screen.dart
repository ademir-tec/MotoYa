import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/models/avatar.dart';
import '../../shared/widgets/onboarding_scaffold.dart';
import 'onboarding_controller.dart';
import 'username_service.dart';

/// RF-A03 / RF-A04: passengers pick a predefined avatar, the name drivers
/// see and a unique alias. With [editing] it is "Editar alias y avatar"
/// from the profile instead of the last onboarding step.
class AvatarScreen extends ConsumerStatefulWidget {
  const AvatarScreen({super.key, this.editing = false});

  final bool editing;

  @override
  ConsumerState<AvatarScreen> createState() => _AvatarScreenState();
}

/// Where the alias check is.
enum _Check { none, checking, free, taken }

const _takenMessage = 'Ese alias ya existe. Elige otro';

class _AvatarScreenState extends ConsumerState<AvatarScreen> {
  late final _name = TextEditingController(
    text: ref.read(onboardingProvider).name,
  );
  late final _username = TextEditingController(
    text: ref.read(onboardingProvider).username,
  );

  /// While editing, nothing changes until the passenger saves.
  late String _avatarId = ref.read(onboardingProvider).avatarId;
  String? _nameError;
  String? _usernameError;
  var _check = _Check.none;
  List<String> _suggestions = const [];
  var _saving = false;

  /// The alias is looked up once the passenger stops typing.
  Timer? _checkTimer;

  /// Only the answer for the latest text counts.
  int _checkId = 0;

  String get _current => ref.read(onboardingProvider).username;

  @override
  void initState() {
    super.initState();
    if (_current.isNotEmpty) _check = _Check.free;
  }

  @override
  void dispose() {
    _checkTimer?.cancel();
    _name.dispose();
    _username.dispose();
    super.dispose();
  }

  void _onUsernameChanged(String value) {
    _checkTimer?.cancel();
    _checkId++;
    setState(() {
      _usernameError = null;
      _suggestions = const [];
      _check = _Check.none;
    });
    if (validateUsername(value) != null) return;
    if (usernameKey(value) == usernameKey(_current)) {
      setState(() => _check = _Check.free);
      return;
    }
    _checkTimer = Timer(
      const Duration(milliseconds: 500),
      () => _checkUsername(value),
    );
  }

  Future<void> _checkUsername(String value) async {
    final id = ++_checkId;
    setState(() => _check = _Check.checking);
    final service = ref.read(usernameServiceProvider);
    final free = await service.isAvailable(value);
    if (!mounted || id != _checkId) return;
    if (free) {
      setState(() => _check = _Check.free);
      return;
    }
    setState(() {
      _check = _Check.taken;
      _usernameError = _takenMessage;
    });
    final suggestions = await suggestUsernames(service, value);
    if (!mounted || id != _checkId) return;
    setState(() => _suggestions = suggestions);
  }

  void _useSuggestion(String username) {
    _username.text = username;
    _username.selection = TextSelection.collapsed(offset: username.length);
    _onUsernameChanged(username);
  }

  Future<void> _continue() async {
    if (_saving) return;
    final nameError = validateName(_name.text);
    final usernameError =
        validateUsername(_username.text) ??
        (_check == _Check.taken ? _takenMessage : null);
    setState(() {
      _nameError = nameError;
      _usernameError = usernameError;
    });
    if (nameError != null || usernameError != null) return;

    // The server checks again on saving: someone may have just taken it.
    _checkTimer?.cancel();
    final id = ++_checkId;
    setState(() => _saving = true);
    final claimed = await ref
        .read(usernameServiceProvider)
        .claim(
          _username.text.trim(),
          previous: _current.isEmpty ? null : _current,
        );
    if (!mounted || id != _checkId) return;
    setState(() {
      _saving = false;
      if (!claimed) {
        _check = _Check.taken;
        _usernameError = _takenMessage;
      }
    });
    if (!claimed) return;

    final profile = ref.read(onboardingProvider.notifier);
    profile.chooseAvatar(_avatarId);
    profile.setIdentity(name: _name.text, username: _username.text);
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

    final Widget? status = switch (_check) {
      _Check.checking => const Padding(
        padding: EdgeInsets.all(14),
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
      _Check.free => const Icon(
        Icons.check_circle,
        color: AppColors.positive,
        semanticLabel: 'Alias disponible',
      ),
      _Check.taken => const Icon(Icons.error, color: AppColors.sos),
      _Check.none => null,
    };

    return OnboardingScaffold(
      step: widget.editing ? null : 3,
      showLogo: !widget.editing,
      action: FilledButton(
        onPressed: _saving ? null : _continue,
        child: _saving
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              )
            : Text(widget.editing ? 'Guardar' : 'Continuar'),
      ),
      children: [
        Text(
          widget.editing ? 'Editar alias y avatar' : 'Elige tu avatar',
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
          controller: _name,
          maxLength: 20,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Tu nombre',
            hintText: 'Ej. Juan Quispe',
            helperText: 'Lo verán los conductores al negociar',
            errorText: _nameError,
          ),
          onChanged: (_) => setState(() => _nameError = null),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _username,
          maxLength: 20,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.visiblePassword,
          inputFormatters: [FilteringTextInputFormatter.deny(' ')],
          decoration: InputDecoration(
            labelText: 'Alias',
            prefixText: '@',
            hintText: 'juan_huamanga',
            helperText: _check == _Check.free
                ? 'Disponible. Los conductores no lo ven'
                : 'Único y todo junto. Los conductores no lo ven',
            helperStyle: _check == _Check.free
                ? const TextStyle(color: AppColors.positive)
                : null,
            errorText: _usernameError,
            suffixIcon: status,
          ),
          onChanged: _onUsernameChanged,
          onSubmitted: (_) => _continue(),
        ),
        if (_suggestions.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text('Disponibles:', style: text.bodySmall),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final s in _suggestions)
                ActionChip(
                  label: Text('@$s'),
                  onPressed: () => _useSuggestion(s),
                ),
            ],
          ),
        ],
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
                      listenable: _name,
                      builder: (context, _) => Text(
                        _name.text.trim().isEmpty
                            ? 'Tu nombre'
                            : _name.text.trim(),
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
