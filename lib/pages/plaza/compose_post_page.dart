import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../theme/app_colors.dart';

import '../../models/plaza.dart';
import '../../services/app_services_scope.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/app_notice.dart';
import 'plaza_widgets.dart';

/// 发帖：反馈问题、推荐好剧（推荐只能从剧详情页进来，会带上剧卡片）。
/// 成功后返回新帖子。
class ComposePostPage extends StatefulWidget {
  const ComposePostPage({super.key, required this.type, this.drama});

  final PlazaPostType type;
  final PlazaDrama? drama;

  @override
  State<ComposePostPage> createState() => _ComposePostPageState();
}

class _ComposePostPageState extends State<ComposePostPage> {
  AppColors get _colors => AppColors.of(context);

  final _title = TextEditingController();
  final _content = TextEditingController();
  bool _busy = false;
  String? _error;

  /// 选好的截图（最多 4 张），以及已经上传过的地址（重试发布时不用重传）
  final List<_PickedImage> _images = [];
  String? _progress;

  static const _maxImages = 4;

  Future<void> _pickImages() async {
    final left = _maxImages - _images.length;
    if (left <= 0 || _busy) return;
    final List<XFile> files;
    try {
      // 本机先缩到最长边 1600，上传更快；服务端会再压一次并去掉位置等信息
      files = await ImagePicker().pickMultiImage(
          maxWidth: 1600, maxHeight: 1600, imageQuality: 85, limit: left);
    } catch (_) {
      if (mounted) {
        showAppNotice(context,
            message: '打不开相册，请在系统设置里允许访问照片', kind: AppNoticeKind.error);
      }
      return;
    }
    if (files.isEmpty || !mounted) return;
    final picked = <_PickedImage>[];
    for (final f in files.take(left)) {
      final bytes = await f.readAsBytes();
      if (bytes.length > 2 * 1024 * 1024) {
        if (mounted) {
          showAppNotice(context,
              message: '有图片太大，已跳过', kind: AppNoticeKind.error);
        }
        continue;
      }
      picked.add(_PickedImage(bytes));
    }
    if (mounted) setState(() => _images.addAll(picked));
  }

  PlazaPostType get _type => widget.type;

  @override
  void dispose() {
    _title.dispose();
    _content.dispose();
    super.dispose();
  }

  String? _validate() {
    final title = _title.text.trim().characters.length;
    final content = _content.text.trim().characters.length;
    switch (_type) {
      case PlazaPostType.recommend:
        if (widget.drama == null) return '请从剧的详情页推荐';
        if (content < 10) return '推荐理由至少 10 个字';
      case PlazaPostType.feedback:
        if (title < 4) return '标题至少 4 个字';
        if (content < 10) return '问题描述至少 10 个字，写清楚在哪个页面、做了什么、出现了什么';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_busy) return;
    final error = _validate();
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    final plaza = AppServicesScope.maybeOf(context)?.plaza;
    if (plaza == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // 先逐张上传截图，再发帖
      final urls = <String>[];
      for (var i = 0; i < _images.length; i++) {
        final image = _images[i];
        if (image.url == null) {
          setState(() => _progress = '正在上传图片 ${i + 1}/${_images.length}');
          image.url = await plaza.uploadImage(image.bytes);
        }
        urls.add(image.url!);
      }
      if (mounted) setState(() => _progress = null);
      final post = await plaza.create(
        type: _type,
        title: _title.text,
        content: _content.text,
        drama: widget.drama,
        images: urls,
      );
      if (!mounted) return;
      showAppNotice(context,
          message: post.reviewState == 'pending' ? '已发布，审核通过后其他人才能看到' : '发布成功',
          kind: AppNoticeKind.success);
      Navigator.of(context).pop(post);
    } catch (e) {
      if (mounted) setState(() => _error = plazaErrorText(e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _progress = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final (pageTitle, titleLabel, contentLabel, contentHint, maxContent) =
        switch (_type) {
      PlazaPostType.recommend => (
          '推荐好剧',
          '',
          '推荐理由',
          '说说这部剧哪里好看，至少 10 个字',
          500
        ),
      PlazaPostType.feedback => (
          '反馈问题',
          '标题',
          '问题描述',
          '在哪个页面、做了什么、出现了什么问题',
          1000
        ),
    };
    final c = _colors;
    final feedback = _type == PlazaPostType.feedback;
    return Scaffold(
      backgroundColor: c.page,
      appBar: AppBar(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(pageTitle),
        centerTitle: true,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: SizedBox(
                height: 32,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: kBrandRed,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6)),
                  ),
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                      : const Text('发布',
                          style: TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                if (widget.drama != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: PlazaDramaCard(drama: widget.drama!),
                  ),
                // 标题、正文、截图放在同一块浅色底里
                Container(
                  margin: const EdgeInsets.only(top: 12),
                  color: c.surface,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (titleLabel.isNotEmpty) ...[
                          TextField(
                            controller: _title,
                            autofocus: true,
                            maxLength: 40,
                            style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                                color: c.text),
                            decoration: InputDecoration(
                              hintText: '$titleLabel（4–40 字）',
                              hintStyle: TextStyle(
                                  color: c.muted, fontWeight: FontWeight.w400),
                              counterText: '',
                              border: InputBorder.none,
                              contentPadding:
                                  const EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                          Divider(height: 0.5, thickness: 0.5, color: c.stroke),
                        ],
                        TextField(
                          controller: _content,
                          autofocus: titleLabel.isEmpty,
                          minLines: 6,
                          maxLines: 14,
                          maxLength: maxContent,
                          style: TextStyle(
                              fontSize: 15.5, height: 1.55, color: c.text),
                          decoration: InputDecoration(
                            hintText: '$contentLabel：$contentHint',
                            hintStyle: TextStyle(color: c.muted),
                            border: InputBorder.none,
                            counterStyle:
                                TextStyle(fontSize: 12, color: c.muted),
                            contentPadding:
                                const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                        if (feedback) ...[
                          const SizedBox(height: 4),
                          _imageGrid(c),
                        ],
                      ]),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (_progress != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(_progress!,
                                style: TextStyle(
                                    fontSize: 13, color: c.secondary)),
                          ),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(_error!,
                                style: const TextStyle(
                                    color: kDangerRed, fontSize: 13)),
                          ),
                        if (feedback)
                          Text('会自动附带系统和 App 版本，只有管理员能看到。截图所有人可见，注意别带上个人信息。',
                              style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.5,
                                  color: c.secondary)),
                        const SizedBox(height: 6),
                        Text(
                          '请友善发言。不能发网址；留联系方式的内容需要审核后才公开；'
                          '同一账号 60 秒内只能发一帖，每天最多 10 帖。',
                          style: TextStyle(
                              fontSize: 12, color: c.muted, height: 1.5),
                        ),
                      ]),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// 截图：已选的缩略图（右上角可删）+ 「添加图片」格子
  Widget _imageGrid(AppColors c) {
    const size = 84.0;
    Widget tile(Widget child) => SizedBox.square(
          dimension: size,
          child:
              ClipRRect(borderRadius: BorderRadius.circular(6), child: child),
        );
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (var i = 0; i < _images.length; i++)
        Stack(children: [
          tile(Image.memory(_images[i].bytes,
              fit: BoxFit.cover, width: size, height: size, cacheWidth: 252)),
          Positioned(
            top: 0,
            right: 0,
            child: GestureDetector(
              onTap: _busy ? null : () => setState(() => _images.removeAt(i)),
              child: Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                  color: Color(0x99000000),
                  borderRadius:
                      BorderRadius.only(bottomLeft: Radius.circular(6)),
                ),
                alignment: Alignment.center,
                child: const AppIcon('close', size: 12, color: Colors.white),
              ),
            ),
          ),
        ]),
      if (_images.length < _maxImages)
        Semantics(
          button: true,
          label: '添加图片',
          child: GestureDetector(
            onTap: _pickImages,
            child: tile(ColoredBox(
              color: c.raised,
              child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AppIcon('o_add', size: 26, color: c.secondary),
                    const SizedBox(height: 4),
                    Text(
                        _images.isEmpty
                            ? '截图'
                            : '${_images.length}/$_maxImages',
                        style: TextStyle(fontSize: 11.5, color: c.secondary)),
                  ]),
            )),
          ),
        ),
    ]);
  }
}

class _PickedImage {
  _PickedImage(this.bytes);

  final Uint8List bytes;

  /// 上传成功后的地址
  String? url;
}
