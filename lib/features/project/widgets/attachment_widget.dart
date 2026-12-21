import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:provider/provider.dart';
import 'package:mobo_project/core/utils/color_constants.dart';
import '../../../core/services/runtime_permission_service.dart';
import '../../../core/widgets/mobo_button.dart';
import '../../../core/shared/widgets/snackbars/custom_snackbar.dart';
import '../provider/task_provider.dart';

/// Attachment section for a task: lists its files with thumbnails, and lets the
/// user pick, capture, upload, open and delete them. Without a [taskId] files are
/// kept as local drafts and reported through [onLocalAttachmentsChanged].
class AttachmentWidget extends StatefulWidget {
  /// Task whose attachments are listed; null for a task that is not saved yet.
  final int? taskId;
  /// Whether adding files is offered; when false the empty state is read-only.
  final bool showUpload;

  /// Shows the dashed "Add" tile at the end of the list. Pages that offer
  /// their own "Add" action (e.g. in a header) pass false.
  final bool showAddTile;
  /// Called with the not-yet-uploaded draft files (`name`, base64 `datas`) whenever they change.
  final Function(List<Map<String, String>>)? onLocalAttachmentsChanged;
  /// When set, the empty-state hint says to use "Add Attachment" (a parent-provided action) instead of "Edit".
  final VoidCallback? onPickRequested;
  /// Called whenever the number of attachments changes (load/add/delete).
  final ValueChanged<int>? onCountChanged;
  /// Shows a delete badge on each attachment tile.
  final bool allowDelete;

  /// Uploads each picked file to the task right away (the task detail page)
  /// instead of keeping it as a draft until the parent saves (the edit page).
  /// Needs a [taskId].
  final bool uploadOnPick;

  const AttachmentWidget({
    super.key,
    this.taskId,
    this.showUpload = true,
    this.showAddTile = true,
    this.onLocalAttachmentsChanged,
    this.onPickRequested,
    this.onCountChanged,
    this.allowDelete = false,
    this.uploadOnPick = false,
  });

  @override
  State<AttachmentWidget> createState() => AttachmentWidgetState();
}

/// State of [AttachmentWidget]; its public [refresh] and [pickAndUpload] can be called through a `GlobalKey`.
class AttachmentWidgetState extends State<AttachmentWidget> {
  List<Map<String, dynamic>> _attachments = [];
  bool _isLoading = true;
  // Files being sent to the server right now, and how far along.
  bool _isUploading = false;
  int _uploadDone = 0;
  int _uploadTotal = 0;
  // Cache per-attachment image futures so rebuilds don't re-fetch
  final Map<int, Future<String?>> _imageFutures = {};
  // Decoded thumbnail bytes, keyed by [_tileKey]. Decoding once (instead of
  // on every build) gives Image.memory a stable provider, so tiles that were
  // already shown never flash when another file is added or removed.
  final Map<String, Uint8List> _decodedBytes = {};
  // Futures for local (not yet uploaded) drafts — must be stable across
  // rebuilds or FutureBuilder restarts and flashes a spinner every time.
  final Map<String, Future<String?>> _draftFutures = {};

  static String _tileKey(Map<String, dynamic> att) => att['id'] is int
      ? 'id_${att['id']}'
      : 'local_${att['localId']}';

  @override
  void initState() {
    super.initState();
    if (widget.taskId != null) {
      _loadAttachments();
    } else {
      _isLoading = false;
    }
    _retrieveLostImage();
  }

  /// Recover a capture that was lost when Android killed the app process
  /// while the camera/video intent was in the foreground.
  Future<void> _retrieveLostImage() async {
    try {
      final response = await ImagePicker().retrieveLostData();
      if (response.isEmpty) return;
      final file = response.file;
      if (file != null && mounted) {
        await _uploadCapturedFile(file);
      }
    } catch (_) {
      // Ignore — recovery is best-effort and must never crash the screen.
    }
  }

  void _emitCount() {
    final cb = widget.onCountChanged;
    if (cb == null) return;
    final count = _attachments.length;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) cb(count);
    });
  }

  Future<void> _confirmDelete(Map<String, dynamic> att) async {
    final name = att['name'] as String? ?? 'this file';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 32),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Delete Attachment?',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '"$name" will be removed. This action cannot be undone.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: MoboButton.secondary(
                      label: 'Cancel',
                      onPressed: () => Navigator.pop(ctx, false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: MoboButton.primary(
                      label: 'Delete',
                      onPressed: () => Navigator.pop(ctx, true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;

    final id = att['id'];
    if (id is int) {
      setState(() => _isLoading = true);
      final deleted = await context.read<TaskProvider>().deleteAttachment(id);
      if (!mounted) return;
      if (!deleted) {
        setState(() => _isLoading = false);
        CustomSnackbar.showError(context, 'Failed to delete attachment');
        return;
      }
      _imageFutures.remove(id);
      _decodedBytes.remove('id_$id');
      setState(() {
        _attachments.removeWhere((a) => a['id'] == id);
        _isLoading = false;
      });
    } else {
      final key = _tileKey(att);
      _draftFutures.remove(key);
      _decodedBytes.remove(key);
      setState(() => _attachments.remove(att));
      _notifyLocalAttachmentsChanged();
    }
    _emitCount();
  }

  Future<void> _loadAttachments() async {
    if (widget.taskId == null) return;
    final attachments = await context.read<TaskProvider>().fetchAttachments(widget.taskId!);
    if (mounted) {
      setState(() {
        _attachments = attachments;
        _isLoading = false;
      });
      _emitCount();
    }
  }

  /// Re-fetches the attachment list from the server. Call this (via a
  /// GlobalKey) after returning from a screen that may have uploaded new
  /// attachments — this widget's State is reused across parent rebuilds, so
  /// it never re-fetches on its own once `initState` has already run.
  Future<void> refresh() async {
    if (!mounted || widget.taskId == null) return;
    _imageFutures.clear();
    _decodedBytes.clear();
    setState(() => _isLoading = true);
    await _loadAttachments();
  }

  /// Largest file sent in one request. The file travels base64-encoded inside
  /// a JSON-RPC call, so very large ones fail on the way or run the phone out
  /// of memory.
  static const int _maxUploadBytes = 20 * 1024 * 1024;

  /// Opens the picker sheet (photo gallery, camera or video) and uploads or
  /// stages the chosen files. Does nothing while an upload is in progress.
  Future<void> pickAndUpload() async {
    if (_isUploading) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E1E1E) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: isDark ? Colors.grey[700] : Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: const HugeIcon(
                  icon: HugeIcons.strokeRoundedGooglePhotos,
                  size: 24,
                ),
                title: const Text('Photo Gallery'),
                subtitle: const Text('Choose one or more photos'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _handlePicker(ImageSource.gallery, isVideo: false);
                },
              ),
              ListTile(
                leading: const HugeIcon(
                  icon: HugeIcons.strokeRoundedCamera01,
                  size: 24,
                ),
                title: const Text('Take Photo'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _handlePicker(ImageSource.camera, isVideo: false);
                },
              ),
              ListTile(
                leading: const HugeIcon(
                  icon: HugeIcons.strokeRoundedVideo01,
                  size: 24,
                ),
                title: const Text('Record Video'),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _handlePicker(ImageSource.camera, isVideo: true);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _handlePicker(ImageSource source, {bool isVideo = false}) async {
    if (source == ImageSource.camera) {
      final granted =
          await RuntimePermissionService.requestCameraPermission(context);
      if (!granted || !mounted) return;
    }

    try {
      final picker = ImagePicker();
      final List<XFile> files;
      if (isVideo) {
        final video = await picker.pickVideo(source: source);
        files = [if (video != null) video];
      } else if (source == ImageSource.gallery) {
        // Phone photos are several MB each; scaling them down keeps the
        // upload quick and well inside what the server accepts.
        files = await picker.pickMultiImage(imageQuality: 85, maxWidth: 2048);
      } else {
        final photo = await picker.pickImage(
          source: source,
          imageQuality: 85,
          maxWidth: 2048,
        );
        files = [if (photo != null) photo];
      }

      if (files.isEmpty || !mounted) return;
      if (widget.uploadOnPick && widget.taskId != null) {
        await _uploadNow(files);
      } else {
        for (final file in files) {
          if (!mounted) return;
          await _uploadCapturedFile(file);
        }
      }
    } catch (e) {
      if (mounted) {
        CustomSnackbar.showError(context, 'Failed to capture file: $e');
      }
    }
  }

  /// Sends [files] to the task one after another, then reloads the list.
  Future<void> _uploadNow(List<XFile> files) async {
    final taskId = widget.taskId;
    if (taskId == null || !mounted) return;
    final provider = context.read<TaskProvider>();

    setState(() {
      _isUploading = true;
      _uploadDone = 0;
      _uploadTotal = files.length;
    });

    var uploaded = 0;
    final failed = <String>[];
    for (final file in files) {
      try {
        final bytes = await File(file.path).readAsBytes();
        if (bytes.length > _maxUploadBytes) {
          failed.add('${file.name} (over 20 MB)');
        } else {
          final ok = await provider.uploadAttachment(
            taskId,
            file.name,
            base64Encode(bytes),
          );
          ok ? uploaded++ : failed.add(file.name);
        }
      } catch (_) {
        failed.add(file.name);
      }
      if (!mounted) return;
      setState(() => _uploadDone++);
    }

    if (!mounted) return;
    _imageFutures.clear();
    _decodedBytes.clear();
    await _loadAttachments();
    if (!mounted) return;
    setState(() => _isUploading = false);

    if (failed.isEmpty) {
      CustomSnackbar.showSuccess(
        context,
        uploaded == 1 ? 'Attachment uploaded' : '$uploaded attachments uploaded',
      );
    } else {
      CustomSnackbar.showError(
        context,
        uploaded == 0
            ? 'Could not upload ${failed.join(', ')}'
            : '$uploaded uploaded. Could not upload ${failed.join(', ')}',
      );
    }
  }

  Future<void> _uploadCapturedFile(XFile file) async {
    if (!mounted) return;
    setState(() => _isLoading = true);

    try {
      final bytes = await File(file.path).readAsBytes();
      final base64String = base64Encode(bytes);
      final fileName = "Proof_${file.name}";

      if (!mounted) return;

      setState(() {
        _attachments.add({
          'id': null, // null ID indicates a local draft attachment
          'localId': DateTime.now().microsecondsSinceEpoch,
          'name': fileName,
          'datas': base64String,
          'mimetype': _getMimetypeFromExtension(fileName),
        });
        _isLoading = false;
      });

      _emitCount();
      _notifyLocalAttachmentsChanged();
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        CustomSnackbar.showError(context, 'Failed to process attachment: $e');
      }
    }
  }

  String _getMimetypeFromExtension(String fileName) {
    final ext = fileName.split('.').last.toLowerCase();
    switch (ext) {
      case 'png': return 'image/png';
      case 'jpg':
      case 'jpeg': return 'image/jpeg';
      case 'gif': return 'image/gif';
      case 'webp': return 'image/webp';
      case 'pdf': return 'application/pdf';
      default: return 'application/octet-stream';
    }
  }

  Widget _fileIcon(String mimetype, String name) {
    final ext = name.split('.').last.toLowerCase();
    if (mimetype.startsWith('image/')) {
      return const HugeIcon(icon: HugeIcons.strokeRoundedImage01, color: ColorConstants.primaryRed, size: 28);
    } else if (mimetype == 'application/pdf' || ext == 'pdf') {
      return const HugeIcon(icon: HugeIcons.strokeRoundedFile01, color: Colors.red, size: 28);
    } else if (ext == 'doc' || ext == 'docx') {
      return const HugeIcon(icon: HugeIcons.strokeRoundedFile01, color: Colors.blue, size: 28);
    } else if (ext == 'xls' || ext == 'xlsx' || ext == 'csv') {
      return const HugeIcon(icon: HugeIcons.strokeRoundedFile01, color: Colors.green, size: 28);
    } else if (ext == 'mp4' || ext == 'mov' || ext == 'avi' || ext == 'mkv') {
      return const HugeIcon(icon: HugeIcons.strokeRoundedVideo01, color: Colors.purple, size: 28);
    } else {
      return const HugeIcon(icon: HugeIcons.strokeRoundedFile01, color: Colors.grey, size: 28);
    }
  }

  void _notifyLocalAttachmentsChanged() {
    if (widget.onLocalAttachmentsChanged != null) {
      final localList = _attachments
          .where((att) => att['id'] == null)
          .map((att) => {
                'name': att['name'] as String,
                'datas': att['datas'] as String,
              })
          .toList();
      widget.onLocalAttachmentsChanged!(localList);
    }
  }

  Future<void> _openAttachment(Map<String, dynamic> att) async {
    final name = att['name'] as String? ?? '';
    final mimetype = att['mimetype'] as String? ?? '';
    final isImage = mimetype.startsWith('image/') ||
        name.toLowerCase().endsWith('.jpg') ||
        name.toLowerCase().endsWith('.jpeg') ||
        name.toLowerCase().endsWith('.png') ||
        name.toLowerCase().endsWith('.gif') ||
        name.toLowerCase().endsWith('.webp');

    if (isImage) {
      String? base64Data = att['datas'] as String?;
      if (base64Data == null && att['id'] is int) {
        setState(() => _isLoading = true);
        try {
          final result = await context.read<TaskProvider>().fetchAttachmentData(att['id'] as int);
          if (result != null) {
            base64Data = result;
          }
        } catch (e) {
          if (mounted) {
            CustomSnackbar.showError(context, 'Failed to download image: $e');
          }
        } finally {
          if (mounted) {
            setState(() => _isLoading = false);
          }
        }
      }

      if (base64Data != null && mounted) {
        showDialog(
          context: context,
          builder: (context) => Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: EdgeInsets.zero,
            child: Stack(
              alignment: Alignment.center,
              children: [
                InteractiveViewer(
                  maxScale: 4.0,
                  child: Image.memory(
                    base64Decode(base64Data!),
                    fit: BoxFit.contain,
                  ),
                ),
                Positioned(
                  top: 40,
                  right: 20,
                  child: CircleAvatar(
                    backgroundColor: Colors.black54,
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        if (mounted) {
          CustomSnackbar.showError(context, 'Unable to load image data.');
        }
      }
    } else {
      // Non-image attachments: open via Odoo download link if stored on server
      if (att['id'] is int) {
        final session = await context.read<TaskProvider>().getSession();
        if (session != null) {
          final serverUrl = session.serverUrl;
          final urlString = "$serverUrl/web/content/${att['id']}?download=true";
          final uri = Uri.parse(urlString);
          try {
            if (await canLaunchUrl(uri)) {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            } else {
              if (mounted) {
                CustomSnackbar.showError(context, 'Could not launch URL: $urlString');
              }
            }
          } catch (e) {
            if (mounted) {
              CustomSnackbar.showError(context, 'Error launching attachment: $e');
            }
          }
        }
      } else {
        if (mounted) {
          CustomSnackbar.showInfo(context, 'Cannot open local draft files of non-image type.');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Body: loading / empty / list ──────────────────────────────────
        if (_isLoading && _attachments.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: CircularProgressIndicator(
                color: ColorConstants.primaryRed,
                strokeWidth: 2,
              ),
            ),
          )
        else if (_attachments.isEmpty)
          widget.showUpload
              ? _buildDropZone(isDark)
              : _buildEmptyState(isDark)
        else ...[
          if (_isUploading) _buildUploadProgress(isDark),
          _buildAttachmentList(isDark),
        ],
      ],
    );
  }

  /// The empty state of a page that can upload: a dashed drop zone the whole
  /// width of the card. Tapping it opens the picker.
  Widget _buildDropZone(bool isDark) {
    const primary = ColorConstants.primaryRed;
    final fill = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFF1F3F5);
    final dash = isDark ? Colors.grey[600]! : Colors.grey[400]!;
    final text = isDark ? Colors.grey[300]! : const Color(0xFF1F2937);

    return Semantics(
      button: true,
      label: 'Upload attachments',
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _isUploading ? null : pickAndUpload,
        child: CustomPaint(
          foregroundPainter: _DashedBorderPainter(color: dash, radius: 16),
          child: Container(
            width: double.infinity,
            height: 150,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(16),
            ),
            child: _isUploading
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: primary,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        _uploadTotal > 1
                            ? 'Uploading $_uploadDone of $_uploadTotal...'
                            : 'Uploading...',
                        style: GoogleFonts.manrope(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: text,
                        ),
                      ),
                    ],
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      HugeIcon(
                        icon: HugeIcons.strokeRoundedFileUpload,
                        color: isDark ? Colors.white : Colors.black,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Upload Image',
                        style: TextStyle(
                          color: isDark ? Colors.white : Colors.black,
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  /// Shown above the list while files are being sent.
  Widget _buildUploadProgress(bool isDark) {
    final value = _uploadTotal == 0 ? null : _uploadDone / _uploadTotal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _uploadTotal > 1
                ? 'Uploading $_uploadDone of $_uploadTotal...'
                : 'Uploading...',
            style: GoogleFonts.manrope(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 4,
              color: ColorConstants.primaryRed,
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.grey[200],
            ),
          ),
        ],
      ),
    );
  }

  /// The "+ Add" tile at the end of the list of a page that can upload.
  Widget _buildAddTile(bool isDark) {
    final color = isDark ? Colors.grey[400]! : Colors.grey[600]!;
    return Container(
      width: 100,
      margin: const EdgeInsets.only(right: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _isUploading ? null : pickAndUpload,
        child: CustomPaint(
          painter: _DashedBorderPainter(
            color: isDark ? Colors.grey[600]! : Colors.grey[400]!,
            radius: 12,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              HugeIcon(
                icon: HugeIcons.strokeRoundedFileUpload,
                color: color,
                size: 26,
              ),
              const SizedBox(height: 8),
              Text(
                'Add',
                style: GoogleFonts.manrope(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 28),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : Colors.grey[50],
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.grey[200]!,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.grey[100],
              shape: BoxShape.circle,
            ),
            child: Center(
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedAttachment,
                color: Colors.grey[400]!,
                size: 26,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'No attachments added yet',
            style: GoogleFonts.manrope(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            widget.onPickRequested != null
                ? 'Tap "Add Attachment" to attach a file'
                : 'Tap "Edit" to attach a file',
            style: GoogleFonts.manrope(
              fontSize: 12,
              color: isDark ? Colors.grey[600] : Colors.grey[400],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAttachmentList(bool isDark) {
    // The "Add" tile leads the row so it stays reachable however many
    // attachments there are, instead of sitting past the scroll end.
    final hasAddTile = widget.showUpload && widget.showAddTile;
    return SizedBox(
      height: 110,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: _attachments.length + (hasAddTile ? 1 : 0),
        itemBuilder: (context, listIndex) {
          if (hasAddTile && listIndex == 0) return _buildAddTile(isDark);
          final index = hasAddTile ? listIndex - 1 : listIndex;
          final att = _attachments[index];
          final name = att['name'] as String? ?? '';
          final mimetype = att['mimetype'] as String? ?? '';
          final isImage = mimetype.startsWith('image/') ||
              name.toLowerCase().endsWith('.jpg') ||
              name.toLowerCase().endsWith('.jpeg') ||
              name.toLowerCase().endsWith('.png') ||
              name.toLowerCase().endsWith('.gif') ||
              name.toLowerCase().endsWith('.webp');
          final base64Data = att['datas'] as String?;

          final id = att['id'] as int?;
          final tileDecoration = BoxDecoration(
            color: isDark
                ? Colors.white.withValues(alpha: 0.06)
                : Colors.grey[50],
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.10)
                  : Colors.grey[200]!,
            ),
          );

          final tile = GestureDetector(
            onTap: () => _openAttachment(att),
            child: Container(
              width: 100,
              clipBehavior: Clip.antiAlias,
              decoration: tileDecoration,
              child: isImage
                  ? FutureBuilder<String?>(
                      future: id != null
                          ? (_imageFutures[id] ??= context
                              .read<TaskProvider>()
                              .fetchAttachmentData(id))
                          : (_draftFutures[_tileKey(att)] ??=
                              Future.value(base64Data)),
                      builder: (context, snapshot) {
                        final b64 = snapshot.data;
                        if (snapshot.connectionState ==
                                ConnectionState.waiting) {
                          return const Center(
                            child: SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: ColorConstants.primaryRed,
                              ),
                            ),
                          );
                        }
                        if (b64 != null && b64 != 'false' && b64.isNotEmpty) {
                          return Stack(
                            children: [
                              Positioned.fill(
                                child: Image.memory(
                                  _decodedBytes[_tileKey(att)] ??=
                                      base64Decode(b64),
                                  gaplessPlayback: true,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => const Center(
                                    child: HugeIcon(
                                      icon: HugeIcons.strokeRoundedImage01,
                                      color: ColorConstants.primaryRed,
                                      size: 28,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: 0, left: 0, right: 0,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4, vertical: 3),
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter,
                                      colors: [
                                        Colors.black.withValues(alpha: 0.65),
                                        Colors.transparent,
                                      ],
                                    ),
                                  ),
                                  child: Text(
                                    name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 9),
                                  ),
                                ),
                              ),
                            ],
                          );
                        }
                        // Failed to load — show primary icon
                        return Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const HugeIcon(
                              icon: HugeIcons.strokeRoundedImage01,
                              color: ColorConstants.primaryRed,
                              size: 28,
                            ),
                            const SizedBox(height: 8),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 6),
                              child: Text(
                                name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: GoogleFonts.manrope(fontSize: 9),
                              ),
                            ),
                          ],
                        );
                      },
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _fileIcon(mimetype, name),
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: GoogleFonts.manrope(fontSize: 9),
                          ),
                        ),
                      ],
                    ),
            ),
          );

          return Container(
            key: ValueKey(_tileKey(att)),
            width: 100,
            margin: const EdgeInsets.only(right: 12),
            child: Stack(
              children: [
                Positioned.fill(child: tile),
                if (widget.allowDelete)
                  Positioned(
                    top: 4,
                    right: 4,
                    child: GestureDetector(
                      onTap: () => _confirmDelete(att),
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(
                          color: Colors.black54,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.close,
                            color: Colors.white, size: 14),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A rounded rectangle drawn with a dashed line: the border of a drop zone.
class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ).deflate(0.75),
      );
    const dash = 7.0;
    const gap = 5.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(distance, distance + dash),
          paint,
        );
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color || old.radius != radius;
}
