import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../models/app_models.dart';
import '../services/pdf_service.dart';

class PdfReaderScreen extends StatefulWidget {
  final Publication publication;
  const PdfReaderScreen({super.key, required this.publication});

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  final PdfViewerController _controller = PdfViewerController();
  PdfTextSearchSession? _searchSession;
  Object? _viewerDocument;
  PdfLocalCopy? _copy;
  PdfReadingData? _reading;
  bool _loading = true;
  bool _downloading = false;
  bool _viewerReady = false;
  int _received = 0;
  int _total = 0;
  int _currentPage = 1;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadPdf();
  }

  @override
  void dispose() {
    _searchSession?.dispose();
    super.dispose();
  }

  Future<void> _loadPdf() async {
    try {
      final local = await PdfService.instance.localCopy(widget.publication.id);
      if (local == null) {
        await _downloadPdf();
        return;
      }
      final reading = await PdfService.instance.loadReadingData(
        widget.publication.id,
        local.version,
      );
      if (!mounted) return;
      setState(() {
        _copy = local;
        _reading = reading;
        _currentPage = reading.lastPage;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _downloading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _downloadPdf() async {
    if (!widget.publication.hasPdf) {
      setState(() {
        _loading = false;
        _error = 'এই প্রকাশনার PDF এখনো প্রকাশিত হয়নি।';
      });
      return;
    }
    setState(() {
      _downloading = true;
      _loading = false;
      _error = null;
      _received = 0;
      _total = widget.publication.pdfSize;
    });
    try {
      final oldFile = _copy?.file;
      final file = await PdfService.instance.download(
        widget.publication,
        onProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _received = received;
            _total = total;
          });
        },
      );
      final local = PdfLocalCopy(
        file: file,
        version: widget.publication.pdfVersion,
      );
      final reading = await PdfService.instance.loadReadingData(
        widget.publication.id,
        widget.publication.pdfVersion,
      );
      if (!mounted) return;
      setState(() {
        _copy = local;
        _reading = reading;
        _currentPage = reading.lastPage;
        _downloading = false;
        _loading = false;
        _error = null;
        _viewerReady = false;
      });
      final old = oldFile;
      if (old != null && old.path != file.path) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          await Future<void>.delayed(const Duration(seconds: 2));
          if (await old.exists()) {
            try {
              await old.delete();
            } catch (_) {}
          }
        });
      }
    } on PdfDownloadCancelled {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = _copy == null ? 'ডাউনলোড বাতিল করা হয়েছে।' : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = e.toString();
      });
    }
  }

  void _cancelDownload() {
    PdfService.instance.cancelDownload(widget.publication.id);
  }

  void _onViewerReady(PdfDocument document, PdfViewerController controller) {
    if (!identical(_viewerDocument, document)) {
      _searchSession?.dispose();
      _viewerDocument = document;
      _searchSession = PdfTextSearchSession(controller, useCompactText: true);
    }
    if (mounted && !_viewerReady) setState(() => _viewerReady = true);
  }

  void _onPageChanged(int? page) {
    if (page == null || page < 1) return;
    setState(() => _currentPage = page);
    PdfService.instance.saveLastPage(
      widget.publication.id,
      _copy?.version ?? widget.publication.pdfVersion,
      page,
    );
  }

  Future<void> _toggleBookmark() async {
    final page = _currentPage;
    final version = _copy?.version ?? widget.publication.pdfVersion;
    final bookmarks = await PdfService.instance.toggleBookmark(
      widget.publication.id,
      version,
      page,
    );
    if (!mounted) return;
    setState(() {
      _reading = PdfReadingData(lastPage: _currentPage, bookmarks: bookmarks);
    });
    final saved = bookmarks.contains(page);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(saved ? 'পৃষ্ঠা $page Bookmark করা হয়েছে' : 'Bookmark সরানো হয়েছে')),
    );
  }

  Future<void> _showBookmarks() async {
    final bookmarks = (_reading?.bookmarks.toList() ?? [])..sort();
    if (bookmarks.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('এখনো কোনো Bookmark যোগ করা হয়নি')),
      );
      return;
    }
    final page = await showDialog<int>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('সেভ করা পৃষ্ঠা'),
        children: bookmarks.map((value) => SimpleDialogOption(
          onPressed: () => Navigator.pop(dialogContext, value),
          child: Row(children: [
            const Icon(Icons.bookmark, size: 19),
            const SizedBox(width: 10),
            Text('পৃষ্ঠা $value'),
          ]),
        )).toList(),
      ),
    );
    if (page != null && _controller.isReady) {
      await _controller.goToPage(pageNumber: page);
    }
  }

  Future<void> _showSearch() async {
    final session = _searchSession;
    if (session == null || !_viewerReady) return;
    final input = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('PDF-এর মধ্যে খুঁজুন'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: input,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'যে শব্দটি খুঁজবেন লিখুন',
                  prefixIcon: Icon(Icons.search),
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) {
                  if (value.trim().isEmpty) {
                    session.resetTextSearch();
                  } else {
                    session.startTextSearch(
                      value.trim(),
                      searchImmediately: true,
                    );
                  }
                },
              ),
              const SizedBox(height: 12),
              AnimatedBuilder(
                animation: session,
                builder: (context, _) {
                  final count = session.totalMatchCount ?? session.matches.length;
                  final status = session.isSearching
                      ? 'খোঁজা হচ্ছে...'
                      : session.isSearchComplete && count == 0
                          ? 'কোনো ফলাফল পাওয়া যায়নি। স্ক্যান করা PDF হলে লেখা সার্চ করা যাবে না।'
                          : '$count টি ফলাফল পাওয়া গেছে';
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(status, style: Theme.of(context).textTheme.bodySmall),
                      if (session.isSearching && session.searchProgress != null)
                        LinearProgressIndicator(value: session.searchProgress),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          IconButton(
                            tooltip: 'আগের ফলাফল',
                            onPressed: session.matches.isEmpty
                                ? null
                                : () => session.goToPrevMatch(),
                            icon: const Icon(Icons.keyboard_arrow_up),
                          ),
                          IconButton(
                            tooltip: 'পরের ফলাফল',
                            onPressed: session.matches.isEmpty
                                ? null
                                : () => session.goToNextMatch(),
                            icon: const Icon(Icons.keyboard_arrow_down),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('বন্ধ করুন'),
          ),
        ],
      ),
    );
    input.dispose();
  }

  Future<void> _goToRelativePage(int delta) async {
    if (!_controller.isReady) return;
    var target = _currentPage + delta;
    if (target < 1) target = 1;
    if (target > _controller.pageCount) target = _controller.pageCount;
    await _controller.goToPage(pageNumber: target);
  }

  Future<void> _goToPage() async {
    if (!_controller.isReady) return;
    final input = TextEditingController(text: '$_currentPage');
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('নির্দিষ্ট পৃষ্ঠায় যান'),
        content: TextField(
          controller: input,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'পৃষ্ঠা নম্বর'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('বাতিল'),
          ),
          FilledButton(
            onPressed: () {
              final page = int.tryParse(input.text.trim());
              if (page != null && page > 0 && page <= _controller.pageCount) {
                Navigator.pop(dialogContext, page);
              }
            },
            child: const Text('যান'),
          ),
        ],
      ),
    );
    input.dispose();
    if (value != null) await _controller.goToPage(pageNumber: value);
  }

  String _sizeLabel(int bytes) {
    if (bytes <= 0) return '';
    return bytes >= 1048576
        ? '${(bytes / 1048576).toStringAsFixed(1)} MB'
        : '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  Widget _downloadPanel() {
    final progress = _total > 0 ? (_received / _total).clamp(0.0, 1.0).toDouble() : null;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.picture_as_pdf_rounded, size: 56, color: Colors.red),
              const SizedBox(height: 14),
              Text(widget.publication.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
              const SizedBox(height: 8),
              if (_downloading) ...[
                const Text('PDF ডাউনলোড হচ্ছে...'),
                const SizedBox(height: 12),
                LinearProgressIndicator(value: progress),
                const SizedBox(height: 8),
                Text(_total > 0
                    ? '${_sizeLabel(_received)} / ${_sizeLabel(_total)}'
                    : _sizeLabel(_received)),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _cancelDownload,
                  icon: const Icon(Icons.close),
                  label: const Text('ডাউনলোড বাতিল'),
                ),
              ] else ...[
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(_error!, textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.red)),
                  ),
                FilledButton.icon(
                  onPressed: _downloadPdf,
                  icon: const Icon(Icons.download),
                  label: const Text('আবার ডাউনলোড করুন'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _updateBanner() {
    final currentVersion = _copy?.version ?? 0;
    if (currentVersion >= widget.publication.pdfVersion) {
      return const SizedBox.shrink();
    }
    final progress = _total > 0 ? (_received / _total).clamp(0.0, 1.0).toDouble() : null;
    return Material(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.system_update_alt, size: 19),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('এই প্রকাশনার নতুন PDF সংস্করণ পাওয়া গেছে।',
                    style: TextStyle(fontWeight: FontWeight.w600)),
              ),
              if (!_downloading)
                TextButton(onPressed: _downloadPdf, child: const Text('আপডেট করুন')),
              if (_downloading)
                TextButton(onPressed: _cancelDownload, child: const Text('বাতিল')),
            ]),
            if (_downloading) ...[
              LinearProgressIndicator(value: progress),
              const SizedBox(height: 4),
              Text(_total > 0
                  ? '${_sizeLabel(_received)} / ${_sizeLabel(_total)}'
                  : _sizeLabel(_received),
                  style: Theme.of(context).textTheme.bodySmall),
            ],
            if (_error != null)
              Text(_error!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final local = _copy;
    final ready = local != null && !_loading;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.publication.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (ready && _viewerReady)
            IconButton(
              tooltip: 'আগের পৃষ্ঠা',
              onPressed: _currentPage > 1 ? () => _goToRelativePage(-1) : null,
              icon: const Icon(Icons.chevron_left),
            ),
          if (ready && _viewerReady)
            IconButton(
              tooltip: 'পরের পৃষ্ঠা',
              onPressed: _currentPage < _controller.pageCount ? () => _goToRelativePage(1) : null,
              icon: const Icon(Icons.chevron_right),
            ),
          if (ready && _viewerReady)
            TextButton(
              onPressed: _goToPage,
              child: Text('$_currentPage/${_controller.pageCount}'),
            ),
          if (ready && _viewerReady)
            IconButton(
              tooltip: 'PDF-এর মধ্যে খুঁজুন',
              onPressed: _showSearch,
              icon: const Icon(Icons.search),
            ),
          if (ready && _viewerReady && (_searchSession?.matches.isNotEmpty ?? false))
            IconButton(
              tooltip: 'Search highlight মুছুন',
              onPressed: () {
                _searchSession?.resetTextSearch();
                setState(() {});
              },
              icon: const Icon(Icons.search_off_outlined),
            ),
          if (ready && _viewerReady)
            IconButton(
              tooltip: 'এই পৃষ্ঠা Bookmark করুন',
              onPressed: _toggleBookmark,
              icon: Icon((_reading?.bookmarks.contains(_currentPage) ?? false)
                  ? Icons.bookmark
                  : Icons.bookmark_border),
            ),
          if (ready && _viewerReady)
            IconButton(
              tooltip: 'সেভ করা পৃষ্ঠা',
              onPressed: _showBookmarks,
              icon: const Icon(Icons.bookmarks_outlined),
            ),
        ],
      ),
      body: _loading || (local == null && _downloading)
          ? _downloadPanel()
          : local == null
              ? _downloadPanel()
              : Column(
                  children: [
                    _updateBanner(),
                    if (ready && _viewerReady && _controller.pageCount > 0)
                      LinearProgressIndicator(
                        value: _currentPage / _controller.pageCount,
                        minHeight: 3,
                      ),
                    Expanded(
                      child: PdfViewer.file(
                        local.file.path,
                        key: ValueKey('pdf-${widget.publication.id}-${local.version}'),
                        controller: _controller,
                        initialPageNumber: _reading?.lastPage ?? 1,
                        params: PdfViewerParams(
                          onViewerReady: _onViewerReady,
                          onPageChanged: _onPageChanged,
                          pagePaintCallbacks: _searchSession == null
                              ? const []
                              : [_searchSession!.pageTextMatchPaintCallback],
                        ),
                      ),
                    ),
                  ],
                ),
      floatingActionButton: ready && _viewerReady
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.small(
                  heroTag: 'pdf-zoom-in',
                  tooltip: 'Zoom In',
                  onPressed: () => _controller.zoomUp(),
                  child: const Icon(Icons.add),
                ),
                const SizedBox(height: 8),
                FloatingActionButton.small(
                  heroTag: 'pdf-zoom-out',
                  tooltip: 'Zoom Out',
                  onPressed: () => _controller.zoomDown(),
                  child: const Icon(Icons.remove),
                ),
              ],
            )
          : null,
    );
  }
}
