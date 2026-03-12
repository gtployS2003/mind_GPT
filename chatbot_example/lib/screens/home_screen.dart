import 'package:flutter/material.dart';
import 'chat_history_screen.dart';
import 'notification_screen.dart';
import 'phone_screen.dart';
import 'setting_screen.dart';
import 'login_screen.dart';
import '../services/user_service.dart';

// เพิ่ม: ถ้ามีวิดเจ็ตเหล่านี้แล้วจะโชว์ UI สวยตาม mockup
// ถ้ายังไม่มี ให้สร้างตามที่ผมให้ไว้ก่อนหน้า
import '../theme/app_theme.dart';
import '../widgets/section_card.dart';
import '../widgets/mood_selector.dart';
import '../widgets/tip_checkbox_tile.dart';

class HomeArgs {
  final String? username;
  final String? token;
  final int? userId;
  final int? tab;
  const HomeArgs({this.username, this.token, this.userId, this.tab});
}

class HomeScreen extends StatefulWidget {
  static const routeName = '/home';
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;
  String _username = 'ผู้ใช้';
  String? _token;
  int? _userId;

  bool _readArgsOnce = false;
  bool _redirecting = false;
  @override
  void initState() {
    super.initState();
    _loadMe();
  }

  Future<void> _loadMe() async {
    // ถ้า _username ถูกส่งมาจาก args แล้ว ไม่ต้องโหลดซ้ำ
    if (_username != 'ผู้ใช้') return;
    try {
      final me = await UserService.instance().getMe();
      if (mounted && me?['username'] != null) {
        setState(() => _username = me!['username'] as String);
      }
    } catch (_) {
      /* เงียบไว้ */
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_readArgsOnce) return;

    final raw = ModalRoute.of(context)?.settings.arguments;
    if (raw is HomeArgs) {
      _username = raw.username ?? _username;
      _token = raw.token;
      _userId = raw.userId;
      final t = raw.tab;
      if (t != null && t >= 0 && t < 5) _index = t;
    } else if (raw is Map) {
      _username = (raw['username'] as String?) ?? _username;
      _token = raw['token'] as String?;
      _userId = raw['userId'] as int?;
      final initTab = raw['tab'];
      if (initTab is int && initTab >= 0 && initTab < 5) _index = initTab;
    }

    _readArgsOnce = true;
  }

  @override
  Widget build(BuildContext context) {
    // ถ้า token ไม่มี/ว่าง -> กลับหน้า Login (กันยิงซ้ำด้วย flag)
    if ((_token == null || _token!.isEmpty) && !_redirecting) {
      _redirecting = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.pushReplacementNamed(context, LoginScreen.routeName);
      });
      return const SizedBox.shrink();
    }

    // pages ต้องไม่โยน ! ใส่ _userId ถ้ามันอาจเป็น null
    final pages = <Widget>[
      _HomeMain(
        username: _username,
        onTapPhone: () => setState(() => _index = 3),
      ),
      if (_token != null && _token!.isNotEmpty && _userId != null)
        ChatHistoryScreen(token: _token!, userId: _userId!)
      else
        const Center(child: Text('กรุณาเข้าสู่ระบบใหม่เพื่อดูประวัติแชท')),
      const NotificationScreen(),
      if (_token != null && _token!.isNotEmpty && _userId != null)
        PhoneScreen(token: _token!, userId: _userId!),
      const SettingScreen(),
    ];

    return Scaffold(
      body: IndexedStack(index: _index, children: pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        type: BottomNavigationBarType.fixed,
        onTap: (i) => setState(() => _index = i),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_filled),
            label: 'หน้าแรก',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.chat_bubble_outline),
            label: 'แชท',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.notifications_none),
            label: 'แจ้งเตือน',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.phone_outlined),
            label: 'โทรศัพท์',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings_outlined),
            label: 'ตั้งค่า',
          ),
        ],
      ),
    );
  }
}

// ===== หน้า "หน้าแรก" ตาม mockup =====
class _HomeMain extends StatefulWidget {
  final String username;
  final VoidCallback? onTapPhone; // 👈 เพิ่ม
  const _HomeMain({required this.username, this.onTapPhone});

  @override
  State<_HomeMain> createState() => _HomeMainState();
}

class _HomeMainState extends State<_HomeMain> {
  Mood? _mood;
  final _tips = <String>[
    'หายใจเข้าลึก ๆ 3 ครั้งก่อนจะกดตอบ',
    'จำไว้ว่าคุณไม่จำเป็นต้องสมบูรณ์แบบทุกวัน 🙂',
  ];
  final Set<int> _checked = {};

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.titleLarge;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const SizedBox(height: 8),
        // การ์ดฟ้า: ประเมินด้วย AI
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 10),
                  Text(
                    'สวัสดี',
                    style: title?.copyWith(
                      fontWeight: FontWeight.w300,
                      fontSize: 28,
                    ),
                  ),
                  const SizedBox(height: 4), // 👈 ระยะเว้นบรรทัดที่ต้องการ
                  Text(
                    widget.username,
                    style: title?.copyWith(
                      fontWeight: FontWeight.w900,
                      fontSize: 28,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 20),
            const CircleAvatar(radius: 22, backgroundColor: Colors.black12),
          ],
        ),
        const SizedBox(height: 8),

        SectionCard(
          color: AppTheme.primary,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 6),
                    Text(
                      'วันนี้คุณรู้สึกอย่างไรบ้าง',
                      style: title?.copyWith(
                        fontWeight: FontWeight.w300,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'ประเมินด้วยการสนทนากับ AI',
                      style: title?.copyWith(
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
              IconButton(
                onPressed: () {
                  // ไปหน้าแชต/เริ่ม screening
                  Navigator.of(context).pushNamed('/chat');
                },
                icon: CircleAvatar(
                  backgroundColor: Colors.white,
                  radius: 18,
                  child: const Icon(
                    Icons.play_arrow,
                    color: AppTheme.primaryDark,
                  ),
                ),
              ),
            ],
          ),
        ),

        // การ์ดขาว: ติดตามอารมณ์
        SectionCard(
          color: Colors.white,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 6),
              Text(
                'การติดตามอารมณ์ประจำวัน',
                style: title?.copyWith(
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 6),
              MoodSelector(onChanged: (m) => _mood = m),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity, // เต็มความกว้างในการ์ด
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFB7677), // ชมพูเข้ม
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(23),
                    ),
                    elevation: 0,
                    textStyle: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                  onPressed: _mood == null
                      ? null // ยังไม่เลือกอารมณ์ -> ปุ่มเป็น disabled
                      : () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('บันทึกอารมณ์แล้ว')),
                          );
                          // TODO: await InsightApi().saveMood(_mood!.name);
                        },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [Text('บันทึก')],
                  ),
                ),
              ),

              const SizedBox(height: 10),

              // ปุ่ม "แสดงเพิ่มเติม"
              SizedBox(
                width: double.infinity,
                child: SizedBox(
                  height: 44,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      side: BorderSide(
                        color: Color(0xFFFB7677), // ฟ้าอ่อนตามธีม
                        width: 2,
                      ),
                      foregroundColor: Colors.black87,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(23),
                      ),
                      textStyle: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    onPressed: () {
                      // TODO: เปิดหน้าประวัติอารมณ์
                    },
                    child: const Text('แสดงเพิ่มเติม'),
                  ),
                ),
              ),
            ],
          ),
        ),

        // การ์ดฟ้า: คำแนะนำรายวัน
        SectionCard(
          color: AppTheme.primary,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'คำแนะนำรายวันจาก AI',
                style: title?.copyWith(
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                ),
              ),
              const SizedBox(height: 10),
              ...List.generate(_tips.length, (i) {
                return TipCheckboxTile(
                  text: _tips[i],
                  checked: _checked.contains(i),
                  onChanged: (v) {
                    setState(() {
                      if (v == true) {
                        _checked.add(i);
                      } else {
                        _checked.remove(i);
                      }
                    });
                  },
                );
              }),
            ],
          ),
        ),

        // การ์ดชมพู: ขอความช่วยเหลือทันที
        SectionCard(
          color: Color(0xFFFB7677),
          child: Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'หากวันนี้คุณรู้สึกต้องการ',
                      style: TextStyle(
                        fontWeight: FontWeight.w300,
                        fontSize: 16,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'คนช่วยเหลือทันที',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 17,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'โปรดติดต่อ',
                      style: TextStyle(
                        fontWeight: FontWeight.w300,
                        fontSize: 15,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: widget.onTapPhone, // 👈 เรียก callback
                icon: CircleAvatar(
                  backgroundColor: Colors.white,
                  radius: 18,
                  child: const Icon(Icons.play_arrow, color: Color(0xFFFB7677)),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
