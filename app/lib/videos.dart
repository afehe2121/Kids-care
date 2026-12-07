import 'dart:async';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import 'main.dart';

String? ytId(String s) {
  final t = s.trim();
  if (RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(t)) return t;
  final u = Uri.tryParse(t);
  if (u == null) return null;
  String? id;
  if (u.host.contains('youtu.be')) id = u.pathSegments.isEmpty ? null : u.pathSegments.first;
  else if (u.host.contains('youtube.com')) id = u.queryParameters['v'] ?? (u.pathSegments.length >= 2 && (u.pathSegments[0] == 'shorts' || u.pathSegments[0] == 'embed') ? u.pathSegments[1] : null);
  return id != null && RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(id) ? id : null;
}

/// Checks with YouTube's oEmbed whether the video exists and allows embedding.
/// Returns [ok(true/false/null=unknown), title]. YouTube answers 401/403 when embedding is disabled and 404 when missing.
Future<(bool?, String?)> checkEmbeddable(String id) async {
  bool? ok;
  String? title;
  if (!kIsWeb) {
    // The watch page tells whether the owner allows embedding. Missing flag = unknown (do not block).
    try {
      final r = await http.get(Uri.parse('https://www.youtube.com/watch?v=$id'), headers: {'Accept-Language': 'en', 'Cookie': 'SOCS=CAI; CONSENT=YES+1'}).timeout(const Duration(seconds: 10));
      final body = utf8.decode(r.bodyBytes);
      if (body.contains('"playableInEmbed":false')) ok = false;
      if (body.contains('"playableInEmbed":true')) ok = true;
    } catch (_) {}
  }
  try {
    final r = await http.get(Uri.parse('https://noembed.com/embed?url=${Uri.encodeComponent('https://www.youtube.com/watch?v=$id')}')).timeout(const Duration(seconds: 8));
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    if (m['error'] != null) { ok = false; } else { title = m['title'] as String?; }
  } catch (_) {}
  return (ok, title);
}

String _day() => DateTime.now().toIso8601String().substring(0, 10);

/// Child side: only videos the parent approved, with a daily time allowance. No search, no browsing.
class ChildVideos extends StatefulWidget {
  final Map child;
  const ChildVideos({super.key, required this.child});
  @override
  State<ChildVideos> createState() => _ChildVideosState();
}

class _ChildVideosState extends State<ChildVideos> {
  late Future<List> _f = _load();
  Future<List> _load() async {
    final id = widget.child['id'];
    final c = await sb().from('children').select('video_minutes').eq('id', id).single();
    final v = await sb().from('approved_videos').select().eq('child_id', id).order('created_at');
    final w = await sb().from('watch_log').select('seconds').eq('child_id', id).eq('day', _day());
    return [c['video_minutes'] as int, v, (w as List).isEmpty ? 0 : w.first['seconds'] as int];
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('كرتون 📺')),
        body: FutureBuilder<List>(
          future: _f,
          builder: (c, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final limit = s.data![0] as int, vids = s.data![1] as List, used = s.data![2] as int;
            final left = limit * 60 - used;
            if (limit == 0) return const Center(child: Padding(padding: EdgeInsets.all(24), child: Text('المشاهدة مقفولة دلوقتي. اطلب من بابا يفتحها.', style: TextStyle(fontSize: 18), textAlign: TextAlign.center)));
            if (vids.isEmpty) return const Center(child: Text('مفيش فيديوهات اتضافت لسه'));
            return ListView(padding: const EdgeInsets.all(12), children: [
              Card(color: left > 0 ? Colors.green.shade50 : Colors.red.shade50, child: Padding(padding: const EdgeInsets.all(12), child: Text(left > 0 ? 'باقي لك النهاردة ${(left / 60).ceil()} دقيقة' : 'خلصت وقت المشاهدة النهاردة. نكمل بكرة 😊', style: const TextStyle(fontSize: 16)))),
              for (final v in vids)
                Card(child: ListTile(
                  leading: Image.network('https://img.youtube.com/vi/${v['yt_id']}/default.jpg', width: 80, errorBuilder: (_, __, ___) => const Icon(Icons.play_circle)),
                  title: Text(v['title']),
                  enabled: left > 0,
                  onTap: left > 0 ? () async { await Navigator.push(context, MaterialPageRoute(builder: (_) => _Player(ytId: v['yt_id'], title: v['title'], limitSeconds: limit * 60, usedStart: used))); setState(() => _f = _load()); } : null,
                )),
            ]);
          },
        ),
      );
}

class _Player extends StatefulWidget {
  final String ytId, title;
  final int limitSeconds, usedStart;
  const _Player({required this.ytId, required this.title, required this.limitSeconds, required this.usedStart});
  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  // Web uses the iframe player package. Android/iOS load our own hosted page in a WebView (a real https origin, so YouTube accepts the embed).
  YoutubePlayerController? ctl;
  WebViewController? wv;
  Timer? _t;
  int used = 0, pending = 0;
  bool over = false, failed = false, playing = false;
  StreamSubscription? _sub;

  void _ended() {
    if (!mounted) return;
    try { sb().rpc('complete_activity', params: {'a': 'video'}); } catch (_) {}
    Navigator.pop(context);
  }

  @override
  void initState() {
    super.initState();
    used = widget.usedStart;
    if (kIsWeb) {
      ctl = YoutubePlayerController.fromVideoId(videoId: widget.ytId, autoPlay: true, params: const YoutubePlayerParams(showControls: true, showFullscreenButton: false, strictRelatedVideos: true, enableKeyboard: false, playsInline: true));
      _sub = ctl!.stream.listen((v) {
        if (v.error != YoutubeError.none && mounted && !failed) setState(() => failed = true);
        if (v.playerState == PlayerState.ended) _ended();
      });
    } else {
      final c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..addJavaScriptChannel('Kids', onMessageReceived: (m) {
          final s = m.message;
          if (s == 'state:1') { playing = true; } else if (s.startsWith('state:')) { playing = false; if (s == 'state:0') _ended(); }
          if (s.startsWith('error:') && mounted && !failed) setState(() => failed = true);
        })
        ..setNavigationDelegate(NavigationDelegate(onNavigationRequest: (r) {
          final h = Uri.parse(r.url).host;
          final ok = r.url.startsWith('about:') || h == 'afehe2121.github.io' || h.endsWith('youtube-nocookie.com') || h.endsWith('youtube.com') && r.url.contains('/embed/');
          return ok ? NavigationDecision.navigate : NavigationDecision.prevent;
        }))
        ..loadRequest(Uri.parse('https://afehe2121.github.io/Kids-care/player.html?v=${widget.ytId}'));
      final p = c.platform;
      if (p is AndroidWebViewController) p.setMediaPlaybackRequiresUserGesture(false);
      wv = c;
    }
    _t = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (over) return;
      final isPlaying = kIsWeb ? (await ctl!.playerState) == PlayerState.playing : playing;
      if (!isPlaying) return;
      used++; pending++;
      if (pending >= 15) await _flush();
      if (used >= widget.limitSeconds) {
        over = true;
        if (kIsWeb) { await ctl!.pauseVideo(); } else { await wv!.runJavaScript('player.pauseVideo()'); await wv!.loadHtmlString('<html><body style="background:#000"></body></html>'); }
        await _flush();
        if (mounted) setState(() {});
      } else if (mounted) {
        setState(() {});
      }
    });
  }

  Future<void> _flush() async {
    final p = pending; pending = 0;
    if (p == 0) return;
    try { await sb().rpc('add_watch', params: {'d': _day(), 's': p}); } catch (_) {}
  }

  @override
  void dispose() {
    _t?.cancel();
    _sub?.cancel();
    _flush();
    ctl?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final left = widget.limitSeconds - used;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Column(children: [
        if (failed) Container(width: double.infinity, color: Colors.orange.shade100, padding: const EdgeInsets.all(16), child: const Text('الفيديو ده مش بيشتغل جوه التطبيق (صاحب الفيديو منع التشغيل). قول لبابا يختار فيديو تاني.', textAlign: TextAlign.center, style: TextStyle(fontSize: 16))),
        if (over) Container(width: double.infinity, color: Colors.red.shade100, padding: const EdgeInsets.all(16), child: const Text('خلص وقت المشاهدة النهاردة 😊', textAlign: TextAlign.center, style: TextStyle(fontSize: 18))),
        AspectRatio(aspectRatio: 16 / 9, child: Stack(children: [
          Positioned.fill(child: kIsWeb ? YoutubePlayer(controller: ctl!, aspectRatio: 16 / 9) : WebViewWidget(controller: wv!)),
          if (over) Positioned.fill(child: Container(color: Colors.black87, child: const Center(child: Text('⏰', style: TextStyle(fontSize: 60))))),
        ])),
        Padding(padding: const EdgeInsets.all(12), child: Text('باقي ${(left < 0 ? 0 : left) ~/ 60}:${((left < 0 ? 0 : left) % 60).toString().padLeft(2, '0')}', style: const TextStyle(fontSize: 18))),
      ]),
    );
  }
}

/// Parent side: approve videos by link and set the daily limit.
class VideosAdmin extends StatefulWidget {
  final String childId;
  const VideosAdmin({super.key, required this.childId});
  @override
  State<VideosAdmin> createState() => _VideosAdminState();
}

class _VideosAdminState extends State<VideosAdmin> {
  final link = TextEditingController(), title = TextEditingController();
  late Future<List> _f = _load();
  Future<List> _load() async => [
        (await sb().from('children').select('video_minutes').eq('id', widget.childId).single())['video_minutes'],
        await sb().from('approved_videos').select().eq('child_id', widget.childId).order('created_at'),
      ];
  void _re() => setState(() => _f = _load());

  Future<void> _add() async {
    final id = ytId(link.text);
    if (id == null) { toast(context, 'الرابط مش مفهوم. الصق رابط يوتيوب'); return; }
    final chk = await checkEmbeddable(id);
    if (chk.$1 == false) { if (mounted) toast(context, 'الفيديو ده مش متاح أو صاحبه مانع تشغيله جوه التطبيق. اختار فيديو تاني.'); return; }
    try {
      final t = title.text.trim().isNotEmpty ? title.text.trim() : (chk.$2 ?? 'فيديو');
      await sb().from('approved_videos').insert({'child_id': widget.childId, 'yt_id': id, 'title': t});
      link.clear(); title.clear();
      if (chk.$1 == null && mounted) toast(context, 'اتضاف، بس مقدرتش أتأكد إنه بيشتغل جوه التطبيق. جربه على جهاز الطفل.');
      _re();
    } catch (e) {
      if (mounted) toast(context, 'ما اتضافش (يمكن مضاف قبل كده)');
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('فيديوهات معتمدة')),
        body: FutureBuilder<List>(
          future: _f,
          builder: (c, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final lim = s.data![0] as int, vids = s.data![1] as List;
            return ListView(padding: const EdgeInsets.all(12), children: [
              Row(children: [
                const Text('وقت المشاهدة اليومي: '),
                DropdownButton<int>(value: [0, 15, 30, 45, 60, 90].contains(lim) ? lim : 0, items: [for (final m in [0, 15, 30, 45, 60, 90]) DropdownMenuItem(value: m, child: Text(m == 0 ? 'مقفول' : '$m دقيقة'))], onChanged: (v) async { await sb().from('children').update({'video_minutes': v}).eq('id', widget.childId); _re(); }),
              ]),
              const Text('الطفل يشوف الفيديوهات اللي هنا بس، بدون بحث ولا تصفح.', style: TextStyle(color: Colors.grey)),
              const Divider(),
              TextField(controller: link, decoration: const InputDecoration(labelText: 'رابط فيديو يوتيوب')),
              TextField(controller: title, decoration: const InputDecoration(labelText: 'اسم الفيديو')),
              const SizedBox(height: 8),
              FilledButton.icon(onPressed: _add, icon: const Icon(Icons.add), label: const Text('اعتمد الفيديو')),
              const Divider(),
              for (final v in vids)
                ListTile(
                  leading: Image.network('https://img.youtube.com/vi/${v['yt_id']}/default.jpg', width: 80, errorBuilder: (_, __, ___) => const Icon(Icons.play_circle)),
                  title: Text(v['title']),
                  trailing: IconButton(icon: const Icon(Icons.delete), onPressed: () async { await sb().from('approved_videos').delete().eq('id', v['id']); _re(); }),
                ),
            ]);
          },
        ),
      );
}
