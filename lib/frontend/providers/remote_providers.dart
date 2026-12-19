import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../backend/models/remote_device.dart';
import 'app_providers.dart';

/// Eine Fernbedienung samt ihrer Tasten (reaktiv).
final remoteWithKeysProvider =
    StreamProvider.family<RemoteWithKeys?, String>(
  (ref, remoteId) =>
      ref.watch(remoteRepositoryProvider).watchRemoteWithKeys(remoteId),
);

/// Einzelne Fernbedienung ohne Tasten (reaktiv).
final remoteStreamProvider = StreamProvider.family<RemoteDevice?, String>(
  (ref, remoteId) => ref.watch(remoteRepositoryProvider).watchRemote(remoteId),
);
