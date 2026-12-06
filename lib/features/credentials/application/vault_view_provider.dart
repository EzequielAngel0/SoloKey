import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/entities/credential.dart';

/// Filtros de la bóveda (PAN-2): todo, favoritas, un tipo u ocultas. Las
/// carpetas no son pestaña sino otro filtro ([vaultFolderProvider], DEC-7).
enum VaultFilter {
  all,
  favorites,
  password,
  totp,
  passkey,
  ssh,
  apiKey,
  note,
  hidden,
}

/// User-selectable ordering for the Vault list. [manual] respects the drag
/// order (`sortOrder`); the others are computed. Only [manual] allows drag
/// reordering (reordering a computed order makes no sense).
enum VaultSort { manual, titleAsc, updatedDesc }

/// True when [c] belongs to filter [f]. Las ocultas solo salen con
/// [VaultFilter.hidden]; los demás filtros las dejan fuera. Compartido por el
/// celular y el escritorio.
bool matchesVaultFilter(Credential c, VaultFilter f) {
  if (f == VaultFilter.hidden) return c.isHidden;
  if (c.isHidden) return false;
  return switch (f) {
    VaultFilter.all || VaultFilter.hidden => true,
    VaultFilter.favorites => c.isFavorite,
    VaultFilter.password => c.type == CredentialType.password,
    VaultFilter.totp => c.type == CredentialType.totp,
    VaultFilter.passkey => c.type == CredentialType.passkey,
    VaultFilter.ssh => c.type == CredentialType.sshKey,
    VaultFilter.apiKey => c.type == CredentialType.apiKey,
    VaultFilter.note => c.type == CredentialType.secureNote,
  };
}

/// Returns a NEW list ordered per [sort]. Never mutates [credentials]. [manual]
/// keeps the persisted drag order (`sortOrder` asc, tie-break by title) so the
/// result is deterministic even when several rows share a sortOrder.
List<Credential> sortCredentials(List<Credential> credentials, VaultSort sort) {
  final out = List<Credential>.of(credentials);
  switch (sort) {
    case VaultSort.manual:
      out.sort((a, b) {
        final c = a.sortOrder.compareTo(b.sortOrder);
        return c != 0 ? c : a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });
    case VaultSort.titleAsc:
      out.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    case VaultSort.updatedDesc:
      out.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  }
  return out;
}

/// Selected Vault list ordering. Session-scoped (survives navigation across the
/// app); resets on a cold start. Shared by mobile and desktop so both stay in
/// sync. Kept as a plain [NotifierProvider] (no codegen) to match
/// `credentialHealthProvider` and avoid a build_runner round-trip.
final vaultSortProvider =
    NotifierProvider<VaultSortNotifier, VaultSort>(VaultSortNotifier.new);

class VaultSortNotifier extends Notifier<VaultSort> {
  @override
  VaultSort build() => VaultSort.manual;

  void set(VaultSort sort) => state = sort;
}

/// Selected Vault filter chip. Session-scoped like [vaultSortProvider] so the
/// last chip is remembered while navigating away and back.
final vaultFilterProvider =
    NotifierProvider<VaultFilterNotifier, VaultFilter>(VaultFilterNotifier.new);

class VaultFilterNotifier extends Notifier<VaultFilter> {
  @override
  VaultFilter build() => VaultFilter.all;

  void set(VaultFilter filter) => state = filter;
}

/// Carpeta elegida como filtro de la bóveda (`null` = toda la bóveda). Muestra
/// solo lo que vive directo en esa carpeta; sus subcarpetas salen como
/// pastillas para bajar, y la ruta queda a la vista para subir.
final vaultFolderProvider =
    NotifierProvider<VaultFolderNotifier, String?>(VaultFolderNotifier.new);

class VaultFolderNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void set(String? folderId) => state = folderId;
}

/// Whether the Vault list is in drag-to-reorder mode. Off by default so the
/// drag handle (`≡`) does not clutter the list; the user toggles it on to
/// rearrange, then off to browse. Only meaningful when [VaultSort.manual] is
/// active with no filter/search.
final vaultReorderModeProvider =
    NotifierProvider<VaultReorderModeNotifier, bool>(VaultReorderModeNotifier.new);

class VaultReorderModeNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
  void set(bool value) {
    if (state != value) state = value;
  }
}

/// Icon for a [VaultSort] used in the sort menu.
IconData vaultSortIcon(VaultSort sort) => switch (sort) {
      VaultSort.manual => Icons.drag_indicator_rounded,
      VaultSort.titleAsc => Icons.sort_by_alpha_rounded,
      VaultSort.updatedDesc => Icons.schedule_rounded,
    };
