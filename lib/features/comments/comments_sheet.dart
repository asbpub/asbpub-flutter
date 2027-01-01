import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/asb_tokens.dart';
import '../../core/utils/persian_utils.dart';
import '../../core/utils/platform_utils.dart';
import '../../shared/widgets/asb_close_button.dart';
import '../../shared/widgets/asb_icons.dart';
import '../../shared/widgets/asb_text_context_menu.dart';
import '../../shared/widgets/asb_toast.dart';
import '../auth/auth_modal.dart';
import '../auth/auth_provider.dart';
import 'comments_model.dart';
import 'comments_service.dart';

/// Conversation bottom sheet mirrored from `.comments-sheet` in
/// `css/src/12-comments.css:439-700`.
class CommentsSheet extends ConsumerStatefulWidget {
  const CommentsSheet({
    super.key,
    required this.workKey,
    required this.workTitle,
    this.rootCommentId,
    this.autoFocusReply = false,
  });

  final String workKey;
  final String workTitle;
  final String? rootCommentId;
  final bool autoFocusReply;

  @override
  ConsumerState<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends ConsumerState<CommentsSheet> {
  final _textController = TextEditingController();
  final _inputFocus = FocusNode();
  final Set<String> _likedIds = {};
  final Set<String> _pendingCommentLikes = {};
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
    _inputFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final svc = ref.read(engagementServiceProvider);
      final results = await Future.wait<Object?>([
        svc.fetchComments(widget.workKey),
        svc.loadLikedComments(),
      ]);
      final list = results[0] as List<WorkComment>;
      final savedLiked = results[1] as Set<String>;
      if (!mounted) return;
      WorkComment? autoTarget;
      if (widget.rootCommentId != null && widget.autoFocusReply) {
        for (final c in list) {
          if (c.id == widget.rootCommentId) {
            autoTarget = c;
            break;
          }
        }
      }
      setState(() {
        _likedIds
          ..clear()
          ..addAll(savedLiked);
        _comments = list;
        _loading = false;
        if (autoTarget != null && _replyTarget == null) {
          _replyTarget = autoTarget;
        }
      });
      if (widget.autoFocusReply && autoTarget != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && ref.read(authProvider).isLoggedIn) {
            _inputFocus.requestFocus();
          }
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
    if (!ref.read(authProvider).isLoggedIn) {
      final ok = await showAsbAuthModal(context);
      if (!ok || !mounted) return;
    }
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
            parentId: _replyTarget?.id ?? widget.rootCommentId,
          );
      if (!mounted) return;
      _textController.clear();
      setState(() {
        _submitting = false;
        _replyTarget = null;
        _statusNote = 'دیدگاه شما ثبت شد و پس از بررسی نمایش داده می‌شود.';
      });
      await _load();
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
    if (_pendingCommentLikes.contains(comment.id)) return;
    _pendingCommentLikes.add(comment.id);
    final svc = ref.read(engagementServiceProvider);
    final already = _likedIds.contains(comment.id);
    final nextLiked = !already;
    final previousLikes = comment.likes;
    final optimisticLikes =
        (previousLikes + (nextLiked ? 1 : -1)).clamp(0, 999999);
    setState(() {
      if (already) {
        _likedIds.remove(comment.id);
      } else {
        _likedIds.add(comment.id);
      }
      _comments = [
        for (final c in _comments)
          if (c.id == comment.id) c.copyWith(likes: optimisticLikes) else c,
      ];
    });
    try {
      final updatedLikes = await svc.likeComment(
        workKey: widget.workKey,
        commentId: comment.id,
        unlike: already,
      );
      if (updatedLikes != null) {
        await svc.setCommentLikedLocally(comment.id, nextLiked);
        if (mounted) {
          setState(() {
            _comments = [
              for (final c in _comments)
                if (c.id == comment.id) c.copyWith(likes: updatedLikes) else c,
            ];
          });
        }
        return;
      }
      if (mounted) {
        setState(() {
          if (already) {
            _likedIds.add(comment.id);
          } else {
            _likedIds.remove(comment.id);
          }
          _comments = [
            for (final c in _comments)
              if (c.id == comment.id) c.copyWith(likes: previousLikes) else c,
          ];
        });
        showAsbToast(
          context,
          'ثبت پسند با خطا روبه‌رو شد. دوباره تلاش کنید.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (already) {
            _likedIds.add(comment.id);
          } else {
            _likedIds.remove(comment.id);
          }
          _comments = [
            for (final c in _comments)
              if (c.id == comment.id) c.copyWith(likes: previousLikes) else c,
          ];
        });
        showAsbToast(
          context,
          'ثبت پسند با خطا روبه‌رو شد. دوباره تلاش کنید.',
        );
      }
    } finally {
      _pendingCommentLikes.remove(comment.id);
    }
  }

  void _pickReplyTarget(WorkComment target) {
    setState(() => _replyTarget = target);
    _inputFocus.requestFocus();
  }

  List<WorkComment> _threadReplies(String rootId) {
    final byId = <String, WorkComment>{for (final c in _comments) c.id: c};
    final validIds = <String>{rootId};
    var changed = true;
    while (changed) {
      changed = false;
      for (final c in _comments) {
        if (c.parentId != null &&
            validIds.contains(c.parentId) &&
            !validIds.contains(c.id)) {
          validIds.add(c.id);
          changed = true;
        }
      }
    }
    return _comments
        .where((c) => c.id != rootId && validIds.contains(c.id) && byId.containsKey(c.id))
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final auth = ref.watch(authProvider);
    final byId = <String, WorkComment>{for (final c in _comments) c.id: c};

    WorkComment? rootComment;
    if (widget.rootCommentId != null) {
      rootComment = byId[widget.rootCommentId!];
    }

    Widget buildBody(ScrollController? scrollController) {
      final replies = rootComment != null
          ? _threadReplies(rootComment.id)
          : const <WorkComment>[];

      return Directionality(
        textDirection: TextDirection.rtl,
        child: Container(
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: isDesktopNative
                ? BorderRadius.circular(20)
                : const BorderRadius.vertical(top: Radius.circular(20)),
            border: isDesktopNative ? Border.all(color: palette.border) : null,
          ),
          child: Column(
            children: [
              if (!isDesktopNative) ...[
                const SizedBox(height: 8),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ],
              Padding(
                padding: isDesktopNative
                    ? const EdgeInsets.fromLTRB(16, 12, 16, 10)
                    : const EdgeInsets.fromLTRB(16, 6, 16, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        rootComment != null
                            ? 'گفت‌وگو'
                            : 'دیدگاه‌ها (${PersianUtils.toPersianDigits(_comments.length)})',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                          color: palette.textPrimary,
                        ),
                      ),
                    ),
                    AsbCloseButton(
                      color: palette.textSecondary,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
                Divider(height: 1, color: palette.border),
                Expanded(
                  child: _loading
                      ? const Center(
                          child:
                              CircularProgressIndicator(color: AsbColors.ochre),
                        )
                      : _error != null
                          ? Center(child: Text(_error!))
                          : rootComment != null
                              ? ListView(
                                  controller: scrollController,
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 8, 16, 18),
                                  children: [
                                    // Root message: containerless & 1.02rem body (`12-comments.css:576-590`)
                                    _SheetMessageBlock(
                                      comment: rootComment,
                                      isRoot: true,
                                      liked:
                                          _likedIds.contains(rootComment.id),
                                      onLike: () =>
                                          _toggleCommentLike(rootComment!),
                                      onReply: () =>
                                          _pickReplyTarget(rootComment!),
                                    ),
                                    if (replies.isNotEmpty) ...[
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 10,
                                        ),
                                        child: Text(
                                          'پاسخ‌ها (${PersianUtils.toPersianDigits(replies.length)})',
                                          style: TextStyle(
                                            fontFamily: AsbFonts.ui,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                            color: palette.textSecondary,
                                          ),
                                        ),
                                      ),
                                      for (final r in replies) ...[
                                        _SheetMessageBlock(
                                          comment: r,
                                          isRoot: false,
                                          parentQuote: (r.parentId != null &&
                                                  r.parentId != rootComment.id)
                                              ? byId[r.parentId!]
                                              : null,
                                          liked: _likedIds.contains(r.id),
                                          onLike: () => _toggleCommentLike(r),
                                          onReply: () => _pickReplyTarget(r),
                                        ),
                                        const SizedBox(height: 10),
                                      ],
                                    ],
                                  ],
                                )
                              : _comments.isEmpty
                                  ? Center(
                                      child: Text(
                                        'هنوز دیدگاهی برای این اثر ثبت نشده‌است. اولین دیدگاه را بنویسید!',
                                        textAlign: TextAlign.center,
                                        style:
                                            TextStyle(color: palette.textMuted),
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
                                        final isReply = c.parentId != null &&
                                            c.parentId!.isNotEmpty;
                                        return Padding(
                                          padding: EdgeInsetsDirectional.only(
                                            start: isReply ? 16 : 0,
                                          ),
                                          child: _SheetMessageBlock(
                                            comment: c,
                                            isRoot: !isReply,
                                            boxedEvenIfRoot: true,
                                            parentQuote: (c.parentId != null)
                                                ? byId[c.parentId!]
                                                : null,
                                            liked: _likedIds.contains(c.id),
                                            onLike: () =>
                                                _toggleCommentLike(c),
                                            onReply: () => _pickReplyTarget(c),
                                          ),
                                        );
                                      },
                                    ),
                ),
                if (_statusNote != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 6,
                    ),
                    child: Text(
                      _statusNote!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AsbFonts.ui,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                SafeArea(
                  top: false,
                  child: Container(
                    padding: EdgeInsets.fromLTRB(
                      12,
                      10,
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
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 2,
                                        height: 24,
                                        color: AsbColors.ochre,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'پاسخ به ${_replyTarget!.displayTargetName}: ${_replyTarget!.text}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: AsbFonts.ui,
                                            fontSize: 12,
                                            color: palette.foldForeground,
                                          ),
                                        ),
                                      ),
                                      InkWell(
                                        mouseCursor: SystemMouseCursors.click,
                                        onTap: () =>
                                            setState(() => _replyTarget = null),
                                        borderRadius: BorderRadius.circular(9),
                                        child: Padding(
                                          padding: const EdgeInsets.all(4),
                                          child: AsbSvgIcon(
                                            AsbIcons.close,
                                            size: 20,
                                            color: palette.textSecondary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _textController,
                                      focusNode: _inputFocus,
                                      contextMenuBuilder:
                                          buildAsbTextContextMenu,
                                      maxLines: 3,
                                      minLines: 1,
                                      style: TextStyle(
                                        fontFamily: AsbFonts.primary,
                                        fontSize: 14,
                                        color: palette.textPrimary,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: _replyTarget != null
                                            ? 'پاسخ خود را بنویسید…'
                                            : 'دیدگاه خود را بنویسید…',
                                        hintStyle: TextStyle(
                                          fontFamily: AsbFonts.ui,
                                          fontSize: 13,
                                          color: palette.textMuted,
                                        ),
                                        filled: true,
                                        fillColor: palette.body,
                                        border: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          borderSide:
                                              BorderSide(color: palette.border),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          borderSide:
                                              BorderSide(color: palette.border),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          borderSide: const BorderSide(
                                            color: AsbColors.ochre,
                                          ),
                                        ),
                                        isDense: true,
                                        contentPadding:
                                            const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    height: 42,
                                    child: FilledButton(
                                      onPressed: _submitting ? null : _submit,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: AsbColors.ochre,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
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
                                          : const Text(
                                              'ارسال',
                                              style: TextStyle(
                                                fontFamily: AsbFonts.ui,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          )
                        : SizedBox(
                            width: double.infinity,
                            child: OutlinedButton(
                              onPressed: () => showAsbAuthModal(context),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: palette.foldForeground,
                                side: BorderSide(
                                  color: AsbColors.ochre.withValues(alpha: 0.45),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: const Text(
                                'برای ثبت پاسخ یا دیدگاه وارد شوید',
                                style: TextStyle(
                                  fontFamily: AsbFonts.ui,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        );
      }

    if (isDesktopNative) {
      return SizedBox(
        height: math.min(MediaQuery.sizeOf(context).height * 0.78, 640.0),
        child: buildBody(null),
      );
    }
    return DraggableScrollableSheet(
      initialChildSize: 0.86,
      minChildSize: 0.50,
      maxChildSize: 0.94,
      expand: false,
      builder: (context, scrollController) => buildBody(scrollController),
    );
  }
}

class _SheetMessageBlock extends StatelessWidget {
  const _SheetMessageBlock({
    required this.comment,
    required this.isRoot,
    this.boxedEvenIfRoot = false,
    this.parentQuote,
    required this.liked,
    required this.onLike,
    required this.onReply,
  });

  final WorkComment comment;
  final bool isRoot;
  final bool boxedEvenIfRoot;
  final WorkComment? parentQuote;
  final bool liked;
  final VoidCallback onLike;
  final VoidCallback onReply;

  @override
  Widget build(BuildContext context) {
    final palette = context.asb;
    final useBox = !isRoot || boxedEvenIfRoot;
    final bgColor = comment.isCreatorReply
        ? AsbColors.ochre.withValues(alpha: 0.08)
        : (useBox
            ? Color.lerp(palette.body, palette.surface, 0.45)!
            : Colors.transparent);

    return Container(
      padding: useBox
          ? const EdgeInsetsDirectional.fromSTEB(20, 12, 16, 12)
          : const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: useBox ? BorderRadius.circular(10) : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (parentQuote != null)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: const BoxDecoration(
                border: Border(
                  right: BorderSide(color: AsbColors.ochre, width: 2),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    parentQuote!.displayTargetName,
                    style: TextStyle(
                      fontFamily: AsbFonts.ui,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: palette.foldForeground,
                    ),
                  ),
                  Text(
                    parentQuote!.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AsbFonts.primary,
                      fontSize: 12,
                      color: palette.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      comment.displayAuthorLabel,
                      style: TextStyle(
                        fontFamily: AsbFonts.primary,
                        fontSize: isRoot ? 16 : 14.5,
                        fontWeight: FontWeight.w700,
                        color: comment.isCreatorReply
                            ? palette.foldForeground
                            : palette.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      width: 28,
                      height: 2,
                      decoration: BoxDecoration(
                        color: AsbColors.ochre.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(1),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                comment.date,
                style: TextStyle(
                  fontFamily: AsbFonts.ui,
                  fontSize: 12,
                  color: palette.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            comment.text,
            style: TextStyle(
              fontFamily: AsbFonts.primary,
              fontSize: isRoot ? 15.5 : 14.2,
              color: palette.textPrimary,
              height: 1.8,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              InkWell(
                mouseCursor: SystemMouseCursors.click,
                onTap: onLike,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AsbSvgIcon(
                        liked ? AsbIcons.likeHeartFilled : AsbIcons.likeHeart,
                        size: 16,
                        color: liked
                            ? AsbColors.highlightRed
                            : palette.textSecondary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        PersianUtils.toPersianDigits(comment.likes),
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: liked
                              ? AsbColors.highlightRed
                              : palette.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              InkWell(
                mouseCursor: SystemMouseCursors.click,
                onTap: onReply,
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AsbSvgIcon(
                        AsbIcons.replyArrow,
                        size: 14,
                        color: palette.foldForeground,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'پاسخ',
                        style: TextStyle(
                          fontFamily: AsbFonts.ui,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: palette.foldForeground,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
