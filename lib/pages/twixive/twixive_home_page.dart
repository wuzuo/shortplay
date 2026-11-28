import 'package:flutter/material.dart';

import '../../models/twixive.dart';
import '../../services/api_client.dart';
import '../../theme/app_colors.dart';
import 'twixive_list.dart';

class TwixiveHomePage extends StatelessWidget {
  const TwixiveHomePage({super.key, required this.apiClient});

  final ApiClient apiClient;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return DefaultTabController(
      length: 6,
      child: ColoredBox(
        color: c.surface,
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                labelPadding: const EdgeInsets.symmetric(horizontal: 16),
                indicatorSize: TabBarIndicatorSize.label,
                indicatorColor: const Color(0xFFFF2442),
                labelColor: c.text,
                unselectedLabelColor: c.secondary,
                labelStyle:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                unselectedLabelStyle:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w400),
                dividerColor: c.stroke,
                tabs: const [
                  Tab(text: '首页'),
                  Tab(text: '新剧'),
                  Tab(text: '排行榜'),
                  Tab(text: '趋势'),
                  Tab(text: '用户'),
                  Tab(text: '喜欢')
                ],
              ),
              Expanded(
                  child: TabBarView(children: [
                TwixiveList(apiClient: apiClient, feed: TwixiveFeed.home),
                TwixiveList(apiClient: apiClient, feed: TwixiveFeed.latest),
                TwixiveList(apiClient: apiClient, feed: TwixiveFeed.ranking),
                TwixiveList(apiClient: apiClient, feed: TwixiveFeed.trending),
                TwixiveList(apiClient: apiClient, feed: TwixiveFeed.users),
                TwixiveList(apiClient: apiClient, likedOnly: true),
              ])),
            ],
          ),
        ),
      ),
    );
  }
}

class TwixiveUserPage extends StatelessWidget {
  const TwixiveUserPage(
      {super.key, required this.apiClient, required this.user});

  final ApiClient apiClient;
  final TwixiveUser user;

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.of(context).page,
        appBar: AppBar(
            title: Text(user.label),
            backgroundColor: AppColors.of(context).surface,
            surfaceTintColor: Colors.transparent),
        body: TwixiveList(apiClient: apiClient, user: user),
      );
}
