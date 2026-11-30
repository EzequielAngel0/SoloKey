import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import 'kit/kit.dart';

/// `true` cuando SoloKey pase una auditoría externa: entonces el aviso de
/// [SingleCopyNotice] deja de mostrarse en todas partes (PAN-11).
const kExternalAuditPassed = false;

/// Que SoloKey no sea la única copia de lo crítico (código de recuperación,
/// semillas, llaves) mientras no haya auditoría externa: un error en la cripto
/// o en la sincronización no debe dejar a nadie sin acceso.
class SingleCopyNotice extends StatelessWidget {
  const SingleCopyNotice({super.key});

  @override
  Widget build(BuildContext context) {
    if (kExternalAuditPassed) return const SizedBox.shrink();
    final l = AppLocalizations.of(context);
    return Notice(
      title: l.singleCopyTitle,
      message: l.singleCopyBody,
      icon: Icons.file_copy_outlined,
    );
  }
}
