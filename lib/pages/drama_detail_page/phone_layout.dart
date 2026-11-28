part of '../drama_detail_page.dart';

/// 手机竖屏布局：沉浸式封面、标题信息、紧凑选集条、底部操作栏。
extension _DetailPhoneLayout on _DramaDetailPageState {
  Widget _buildImmersiveHeader() {
    final c = AppColors.of(context);
    final suffix = RegExp(r'第[一二三四五六七八九十百零两0-9]+季$').firstMatch(drama.name);
    final title = suffix == null || suffix.start == 0
        ? drama.name
        : drama.name.substring(0, suffix.start).trim();
    final tags = <String>{
      ...(drama.pureCategoryTags ?? '').split(RegExp(r'[,，·]')),
      ...drama.tags,
    }.map((tag) => tag.trim()).where((tag) => tag.isNotEmpty).take(3);
    final metadata = {
      if (drama.status.isNotEmpty) drama.status,
      if (drama.subTitle?.isNotEmpty ?? false) drama.subTitle!,
    }.join(' · ');
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Text(title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 24,
                  height: 1.25,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -.4,
                  color: c.text)),
        ),
        if (drama.score?.isNotEmpty ?? false) ...[
          const SizedBox(width: 10),
          Container(
            margin: const EdgeInsets.only(top: 4),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: c.accentSoft,
              border: Border.all(color: c.accentSoft),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const AppIcon('star', size: 14, color: detailAccent),
              const SizedBox(width: 2),
              Text(drama.score!,
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: detailAccent)),
            ]),
          ),
        ],
      ]),
      if (metadata.isNotEmpty || tags.isNotEmpty) ...[
        const SizedBox(height: 9),
        Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (metadata.isNotEmpty)
                Text(metadata,
                    style: TextStyle(fontSize: 12, color: c.secondary)),
              ...tags.map((tag) => Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: c.raised,
                        borderRadius: BorderRadius.circular(20)),
                    child: Text(tag,
                        style: TextStyle(fontSize: 11, color: c.secondary)),
                  )),
            ]),
      ],
    ]);
  }

  Future<void> _openAllEpisodes(List<Episode> episodes) async {
    final requestedId = drama.id;
    final season =
        _seasons?.seasons.where((s) => s.id == requestedId).firstOrNull;
    final index = await showDetailEpisodesSheet(
      context: context,
      title: drama.name,
      seasonLabel: season == null ? '' : '第${season.order}季 · ',
      episodes: episodes,
    );
    if (!mounted || requestedId != drama.id || index == null) return;
    _startPlay(context, episodeIndex: index);
  }

  Widget _buildCompactEpisodes() => FutureBuilder<TheaterEpisodesResult>(
        key: ValueKey('compact-episodes-${drama.id}'),
        future: _prefetchedEpisodes,
        builder: (context, snapshot) {
          final episodes = snapshot.data?.toEpisodes() ?? const <Episode>[];
          final seasonSelector = _buildSeasonSelector();
          final c = AppColors.of(context);
          return Column(
            key: const ValueKey('season-episode-selector'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text('选集',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: c.text)),
                if (episodes.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Expanded(
                      child: Text('全${episodes.length}集',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: c.secondary))),
                  TextButton(
                    key: const ValueKey('detail-show-all'),
                    onPressed: () => unawaited(_openAllEpisodes(episodes)),
                    style: TextButton.styleFrom(
                        foregroundColor: c.secondary, padding: EdgeInsets.zero),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('全部 ${episodes.length} 集',
                          style: const TextStyle(fontSize: 12)),
                      const AppIcon('chevron_right', size: 16),
                    ]),
                  ),
                ],
              ]),
              if (seasonSelector != null) ...[
                seasonSelector,
                const SizedBox(height: 6)
              ],
              if (snapshot.hasError)
                Center(
                    child: TextButton(
                        onPressed: () => _refresh(_prefetchEpisodes),
                        child: const Text('选集加载失败，点击重试')))
              else if (!snapshot.hasData)
                const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CupertinoActivityIndicator()))
              else if (episodes.isEmpty)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text('暂无剧集', style: TextStyle(color: c.secondary)))
              else
                DetailEpisodeStrip(
                  key: ValueKey('episodes-${drama.id}'),
                  episodes: episodes,
                  onSelect: (index) => _startPlay(context, episodeIndex: index),
                  onShowAll: () => unawaited(_openAllEpisodes(episodes)),
                ),
            ],
          );
        },
      );

  Widget _buildImmersiveActions(BuildContext context) => DetailActionBar(
        key: const ValueKey('detail-play-bar'),
        isFavorite: _favorite,
        onFavorite: _toggleFavorite,
        onRecommend: AppServicesScope.maybeOf(context) == null
            ? null
            : () => _recommendToPlaza(context),
        onPlay: () => _startPlay(context),
        onDownload: widget.downloadService != null && drama.isTheaterResource
            ? () => _downloadAll(context)
            : null,
        addingDownloads: _addingDownloads,
      );

  Widget _buildSliverAppBar(BuildContext context, Size size) {
    final c = AppColors.of(context);
    return SliverAppBar(
      // 比原封面加高约 30dp，留出更自然的渐隐空间。
      expandedHeight: (size.width * .82).clamp(240.0, 330.0) -
          MediaQuery.paddingOf(context).top,
      pinned: true,
      backgroundColor: c.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: TvTap(
        borderRadius: 24,
        onTap: () => Navigator.of(context).pop(),
        child: Container(
          margin: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: .24),
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: .25),
              width: 0.5,
            ),
          ),
          alignment: Alignment.center,
          child: const AppIcon(
            'back',
            color: Colors.white,
            size: 18,
          ),
        ),
      ),
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            Hero(
              tag: 'drama_cover_${drama.id}',
              child: drama.cover.isNotEmpty
                  ? Image.network(
                      drama.cover,
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      errorBuilder: (_, __, ___) => _buildGradientBg(),
                    )
                  : _buildGradientBg(),
            ),
            // 在较长距离内逐渐过渡到页面底色，避免封面底部出现突兀色带。
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 120,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      c.surface.withAlpha(0x00),
                      c.surface.withAlpha(0x0A),
                      c.surface.withAlpha(0x33),
                      c.surface.withAlpha(0x8C),
                      c.surface.withAlpha(0xE6),
                      c.surface,
                    ],
                    stops: const [0.0, 0.2, 0.46, 0.7, 0.9, 1.0],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
