import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../auth/auth_provider.dart';
import 'comments_model.dart';
import 'comments_service.dart';

class CommentsSheet extends ConsumerStatefulWidget {
  const CommentsSheet({
    super.key,
    required this.workKey,
    required this.workTitle,
  });

  final String workKey;
  final String workTitle;

  @override
  ConsumerState<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends ConsumerState<CommentsSheet> {
  final _textController = TextEditingController();
  final Set<String> _likedIds = {};
  List<WorkComment> _comments = const [];
  bool _loading = true;
  bool _submitting = false;
  String? _error;
  String? _statusNote;
  WorkComment? _replyTarget;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await ref
          .read(engagementServiceProvider)
          .fetchComments(widget.workKey);
      if (mounted) {
        setState(() {
          _comments = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = 'دریافت دیدگاه‌ها ناموفق بود.';
          _loading = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _submitting = true;
      _statusNote = null;
    });
    try {
      await ref.read(engagementServiceProvider).addComment(
            workKey: widget.workKey,
            text: text,
            parentId: _replyTarget?.id,
          );
      if (mounted) {
        _textController.clear();
        setState(() {
          _submitting = false;
          _replyTarget = null;
          _statusNote = 'دیدگاه شما ثبت شد و پس از بررسی نمایش داده می‌شود.';
        });
        await _load();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _statusNote = 'ثبت دیدگاه ناموفق بود. دوباره تلاش کنید.';
        });
      }
    }
  }

  Future<void> _toggleCommentLike(WorkComment comment) async {
    final already = _likedIds.contains(comment.id);
    setState(() {
      if (already) {
        _likedIds.remove(comment.id);
      } else {
        _likedIds.add(comment.id);
      }
    });
    try {
      final updatedLikes = await ref
          .read(engagementServiceProvider)
          .likeComment(
            workKey: widget.workKey,
            commentId: comment.id,
            unlike: already,
          );
      if (updatedLikes != null && mounted) {
        setState(() {
          _comments = [
            for (final c in _comments)
              if (c.id == comment.id) c.copyWith(likes: updatedLikes) else c,
          ];
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final auth = ref.watch(authProvider);

    return DraggableScrollableSheet(
      initialChildSize: 0.78,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: palette.body,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: palette.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'دیدگاه‌ها (${PersianUtils.toPersianDigits(_comments.length)})',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontFamily: AsbFonts.reading,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: palette.border),
              Expanded(
                child: _loading
                    ? const Center(
                        child: CircularProgressIndicator(color: AsbColors.ochre),
                      )
                    : _error != null
                        ? Center(child: Text(_error!))
                        : _comments.isEmpty
                            ? Center(
                                child: Text(
                                  'هنوز دیدگاهی ثبت نشده است. اولین دیدگاه را بنویسید!',
                                  style: TextStyle(color: palette.textMuted),
                                ),
                              )
                            : ListView.separated(
                                controller: scrollController,
                                padding: const EdgeInsets.all(16),
                                itemCount: _comments.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final c = _comments[index];
                                  final isReply =
                                      c.parentId != null && c.parentId!.isNotEmpty;
                                  return Container(
                                    margin: EdgeInsets.only(
                                      right: isReply ? 20 : 0,
                                    ),
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: c.isCreatorReply
                                          ? AsbColors.ochre
                                              .withValues(alpha: 0.08)
                                          : palette.surface,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: c.isCreatorReply
                                            ? AsbColors.ochre
                                                .withValues(alpha: 0.45)
                                            : palette.border,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      c.name,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontFamily: AsbFonts.ui,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        fontSize: 13.5,
                                                      ),
                                                    ),
                                                  ),
                                                  if (c.isCreatorReply) ...[
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 6,
                                                        vertical: 2,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: AsbColors.ochre,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(6),
                                                      ),
                                                      child: Text(
                                                        c.role!,
                                                        style: const TextStyle(
                                                          fontSize: 10,
                                                          color: Colors.white,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            Text(
                                              c.date,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: palette.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          c.text,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            height: 1.7,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            InkWell(
                                              onTap: () =>
                                                  _toggleCommentLike(c),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                  vertical: 3,
                                                ),
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      _likedIds.contains(c.id)
                                                          ? Icons.favorite
                                                          : Icons
                                                              .favorite_border,
                                                      size: 16,
                                                      color: _likedIds
                                                              .contains(c.id)
                                                          ? AsbColors
                                                              .highlightRed
                                                          : palette.textMuted,
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      PersianUtils
                                                          .toPersianDigits(
                                                              c.likes),
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color:
                                                            palette.textMuted,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            if (auth.isLoggedIn)
                                              TextButton(
                                                onPressed: () => setState(
                                                  () => _replyTarget = c,
                                                ),
                                                style: TextButton.styleFrom(
                                                  padding: EdgeInsets.zero,
                                                  minimumSize: const Size(0, 28),
                                                ),
                                                child: const Text(
                                                  'پاسخ',
                                                  style: TextStyle(fontSize: 12),
                                                ),
                                              ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
              ),
              if (_statusNote != null)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Text(
                    _statusNote!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: AsbColors.ochre,
                    ),
                  ),
                ),
              SafeArea(
                top: false,
                child: Container(
                  padding: EdgeInsets.fromLTRB(
                    12,
                    8,
                    12,
                    MediaQuery.of(context).viewInsets.bottom + 10,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surface,
                    border: Border(top: BorderSide(color: palette.border)),
                  ),
                  child: auth.isLoggedIn
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_replyTarget != null)
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      'در پاسخ به ${_replyTarget!.name}',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AsbColors.ochre,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    iconSize: 18,
                                    onPressed: () =>
                                        setState(() => _replyTarget = null),
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                                ],
                              ),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _textController,
                                    maxLines: 3,
                                    minLines: 1,
                                    decoration: const InputDecoration(
                                      hintText: 'دیدگاه خود را بنویسید…',
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                FilledButton(
                                  onPressed: _submitting ? null : _submit,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: AsbColors.ochre,
                                    foregroundColor: Colors.white,
                                  ),
                                  child: _submitting
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Text('ارسال'),
                                ),
                              ],
                            ),
                          ],
                        )
                      : Text(
                          'برای ثبت دیدگاه ابتدا از بخش «ورود» وارد حساب کاربری شوید.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: palette.textMuted,
                          ),
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
