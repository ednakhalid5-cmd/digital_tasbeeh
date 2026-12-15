import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';

const Color green = Color(0xFF123D32);
const Color gold = Color(0xFFD6B15E);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  runApp(const TasbeehApp());
}

class TasbeehApp extends StatefulWidget {
  const TasbeehApp({super.key});

  @override
  State<TasbeehApp> createState() => _TasbeehAppState();
}

class _TasbeehAppState extends State<TasbeehApp> {
  bool isSomali = true;
  bool darkMode = false;

  @override
  void initState() {
    super.initState();
    loadSettings();
  }

  Future<void> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      isSomali = prefs.getBool('somali') ?? true;
      darkMode = prefs.getBool('dark') ?? false;
    });
  }

  Future<void> changeLanguage(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('somali', value);
    setState(() => isSomali = value);
  }

  Future<void> changeTheme(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('dark', value);
    setState(() => darkMode = value);
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Digital Tasbeeh',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: green,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF5F6F1),
        appBarTheme: const AppBarTheme(
          backgroundColor: green,
          foregroundColor: Colors.white,
          centerTitle: true,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: green,
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF101B18),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF123D32),
          foregroundColor: Colors.white,
          centerTitle: true,
        ),
      ),
      themeMode: darkMode ? ThemeMode.dark : ThemeMode.light,
      home: AuthGate(
        isSomali: isSomali,
        darkMode: darkMode,
        onLanguageChanged: changeLanguage,
        onThemeChanged: changeTheme,
      ),
    );
  }
}

// ---------------- AUTHENTICATION ----------------

class AuthGate extends StatelessWidget {
  final bool isSomali;
  final bool darkMode;
  final Function(bool) onLanguageChanged;
  final Function(bool) onThemeChanged;

  const AuthGate({
    super.key,
    required this.isSomali,
    required this.darkMode,
    required this.onLanguageChanged,
    required this.onThemeChanged,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = snapshot.data;

        if (user == null) {
          return LoginPage(isSomali: isSomali);
        }

        return FutureBuilder<void>(
          future: FirebaseFirestore.instance
              .collection('users')
              .doc(user.uid)
              .set({
                'name': user.displayName ?? '',
                'email': user.email ?? '',
                'updatedAt': FieldValue.serverTimestamp(),
              }, SetOptions(merge: true)),
          builder: (context, profileSnapshot) {
            if (profileSnapshot.hasError) {
              return Scaffold(
                body: Center(
                  child: Text(
                    isSomali
                        ? 'Xogta user-ka lama kaydin: ${profileSnapshot.error}'
                        : 'Could not save user data: ${profileSnapshot.error}',
                    textAlign: TextAlign.center,
                  ),
                ),
              );
            }

            if (profileSnapshot.connectionState != ConnectionState.done) {
              return const Scaffold(
                body: Center(child: CircularProgressIndicator()),
              );
            }

            return MainPages(
              isSomali: isSomali,
              darkMode: darkMode,
              onLanguageChanged: onLanguageChanged,
              onThemeChanged: onThemeChanged,
            );
          },
        );
      },
    );
  }
}

class LoginPage extends StatefulWidget {
  final bool isSomali;

  const LoginPage({super.key, required this.isSomali});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final nameController = TextEditingController();

  bool isRegister = false;
  bool loading = false;
  bool hidePassword = true;
  String error = '';

  Future<void> submit() async {
    final email = emailController.text.trim();
    final password = passwordController.text.trim();
    final name = nameController.text.trim();

    if (email.isEmpty || password.isEmpty || (isRegister && name.isEmpty)) {
      setState(() {
        error = widget.isSomali
            ? 'Fadlan buuxi dhammaan meelaha.'
            : 'Please fill in all fields.';
      });
      return;
    }

    setState(() {
      loading = true;
      error = '';
    });

    try {
      if (isRegister) {
        final credential = await FirebaseAuth.instance
            .createUserWithEmailAndPassword(email: email, password: password);

        await credential.user?.updateDisplayName(name);

        await FirebaseFirestore.instance
            .collection('users')
            .doc(credential.user!.uid)
            .set({
              'name': name,
              'email': email,
              'count': 0,
              'target': 100,
              'dhikr': 'SubhanAllah',
              'createdAt': FieldValue.serverTimestamp(),
            }, SetOptions(merge: true));
      } else {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      }
    } on FirebaseAuthException catch (e) {
      setState(() {
        error = authError(e.code, widget.isSomali);
      });
    } catch (e) {
      setState(() {
        error = widget.isSomali
            ? 'Khalad ayaa dhacay. Mar kale isku day.'
            : 'Something went wrong. Please try again.';
      });
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String authError(String code, bool so) {
    if (so) {
      switch (code) {
        case 'email-already-in-use':
          return 'Email-kan hore ayaa loo isticmaalay.';
        case 'invalid-email':
          return 'Email-ka sax ma aha.';
        case 'weak-password':
          return 'Password-ku waa inuu ahaadaa ugu yaraan 6 xaraf.';
        case 'user-not-found':
        case 'wrong-password':
        case 'invalid-credential':
          return 'Email ama password khaldan.';
        case 'network-request-failed':
          return 'Internet-kaaga hubi.';
        default:
          return 'Khalad ayaa dhacay: $code';
      }
    }

    switch (code) {
      case 'email-already-in-use':
        return 'This email is already registered.';
      case 'invalid-email':
        return 'Invalid email address.';
      case 'weak-password':
        return 'Password must be at least 6 characters.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Incorrect email or password.';
      case 'network-request-failed':
        return 'Please check your internet connection.';
      default:
        return 'Something went wrong: $code';
    }
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final so = widget.isSomali;

    return Scaffold(
      body: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [green, Color(0xFF071F19)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(25),
              child: Column(
                children: [
                  const Icon(Icons.mosque, color: gold, size: 85),
                  const SizedBox(height: 12),
                  const Text(
                    'DIGITAL TASBEEH',
                    style: TextStyle(
                      color: gold,
                      fontSize: 27,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    so
                        ? 'Xusnow Alle meel kasta iyo waqti kasta'
                        : 'Remember Allah anytime, anywhere',
                    style: const TextStyle(color: Colors.white70),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 35),
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Column(
                      children: [
                        Text(
                          isRegister
                              ? (so ? 'Samee Account' : 'Create Account')
                              : (so ? 'Soo gal Account-kaaga' : 'Welcome Back'),
                          style: const TextStyle(
                            fontSize: 23,
                            color: green,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 22),
                        if (isRegister) ...[
                          TextField(
                            controller: nameController,
                            decoration: InputDecoration(
                              labelText: so ? 'Magacaaga' : 'Full name',
                              prefixIcon: const Icon(Icons.person),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                            ),
                          ),
                          const SizedBox(height: 15),
                        ],
                        TextField(
                          controller: emailController,
                          keyboardType: TextInputType.emailAddress,
                          decoration: InputDecoration(
                            labelText: 'Email',
                            prefixIcon: const Icon(Icons.email),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                        ),
                        const SizedBox(height: 15),
                        TextField(
                          controller: passwordController,
                          obscureText: hidePassword,
                          decoration: InputDecoration(
                            labelText: so ? 'Password' : 'Password',
                            prefixIcon: const Icon(Icons.lock),
                            suffixIcon: IconButton(
                              onPressed: () {
                                setState(() => hidePassword = !hidePassword);
                              },
                              icon: Icon(
                                hidePassword
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                              ),
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                        ),
                        if (error.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Text(
                            error,
                            style: const TextStyle(color: Colors.red),
                            textAlign: TextAlign.center,
                          ),
                        ],
                        const SizedBox(height: 22),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton(
                            onPressed: loading ? null : submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: green,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(13),
                              ),
                            ),
                            child: loading
                                ? const CircularProgressIndicator(
                                    color: Colors.white,
                                  )
                                : Text(
                                    isRegister
                                        ? (so ? 'IS DIIWAANGELI' : 'SIGN UP')
                                        : (so ? 'SOO GAL' : 'LOGIN'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextButton(
                          onPressed: () {
                            setState(() {
                              isRegister = !isRegister;
                              error = '';
                            });
                          },
                          child: Text(
                            isRegister
                                ? (so
                                      ? 'Account ma leedahay? Soo gal'
                                      : 'Already have an account? Login')
                                : (so
                                      ? 'Account ma lihid? Is diiwaangeli'
                                      : "Don't have an account? Sign up"),
                            style: const TextStyle(color: green),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    '© Digital Tasbeeh',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------- MAIN NAVIGATION ----------------

class MainPages extends StatefulWidget {
  final bool isSomali;
  final bool darkMode;
  final Function(bool) onLanguageChanged;
  final Function(bool) onThemeChanged;

  const MainPages({
    super.key,
    required this.isSomali,
    required this.darkMode,
    required this.onLanguageChanged,
    required this.onThemeChanged,
  });

  @override
  State<MainPages> createState() => _MainPagesState();
}

class _MainPagesState extends State<MainPages> {
  int selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final so = widget.isSomali;

    final pages = [
      HomePage(isSomali: so),
      SettingsPage(
        isSomali: so,
        darkMode: widget.darkMode,
        onLanguageChanged: widget.onLanguageChanged,
        onThemeChanged: widget.onThemeChanged,
      ),
      ProfilePage(isSomali: so),
    ];

    return Scaffold(
      body: IndexedStack(index: selectedIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() => selectedIndex = index);
        },
        indicatorColor: gold.withValues(alpha: 0.25),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.home_outlined),
            selectedIcon: const Icon(Icons.home, color: green),
            label: so ? 'Home' : 'Home',
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings, color: green),
            label: so ? 'Dejinta' : 'Settings',
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            selectedIcon: const Icon(Icons.person, color: green),
            label: so ? 'Profile' : 'Profile',
          ),
        ],
      ),
    );
  }
}

// ---------------- HOME / TASBEEH ----------------

class HomePage extends StatelessWidget {
  final bool isSomali;

  const HomePage({super.key, required this.isSomali});

  final List<String> dhikrList = const [
    'SubhanAllah',
    'Alhamdulillah',
    'Allahu Akbar',
    'Astaghfirullah',
    'La ilaha illallah',
    'Salat alan Nabi',
  ];

  @override
  Widget build(BuildContext context) {
    final so = isSomali;
    final user = FirebaseAuth.instance.currentUser!;
    final userDoc = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Digital Tasbeeh',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.person),
            onPressed: () {
              // Profile waxaa laga helayaa navigation-ka hoose.
            },
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: userDoc.snapshots(),
        builder: (context, snapshot) {
          final data = snapshot.data?.data() ?? {};
          final count = (data['count'] as num?)?.toInt() ?? 0;
          final target = (data['target'] as num?)?.toInt() ?? 100;
          final selectedDhikr = data['dhikr'] as String? ?? 'SubhanAllah';

          final progress = target > 0
              ? (count / target).clamp(0.0, 1.0).toDouble()
              : 0.0;

          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Text(
                  so ? 'Ku soo dhawoow' : 'Welcome',
                  style: const TextStyle(fontSize: 17, color: Colors.grey),
                ),
                Text(
                  user.displayName ?? user.email ?? '',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 22),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: green,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.mosque, color: gold, size: 42),
                      const SizedBox(height: 10),
                      Text(
                        so ? 'XUSUUSINTA MAANTA' : 'TODAY\'S REMEMBRANCE',
                        style: const TextStyle(
                          color: gold,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1,
                        ),
                      ),
                      const SizedBox(height: 20),
                      DropdownButtonFormField<String>(
                        value: dhikrList.contains(selectedDhikr)
                            ? selectedDhikr
                            : dhikrList.first,
                        dropdownColor: green,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                        ),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: Colors.white.withValues(alpha: 0.1),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        items: dhikrList.map((item) {
                          return DropdownMenuItem(
                            value: item,
                            child: Text(item),
                          );
                        }).toList(),
                        onChanged: (value) {
                          if (value != null) {
                            userDoc.set({
                              'dhikr': value,
                            }, SetOptions(merge: true));
                          }
                        },
                      ),
                      const SizedBox(height: 25),
                      Text(
                        '$count',
                        style: const TextStyle(
                          color: gold,
                          fontSize: 65,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        so ? 'Tiradaada' : 'Your count',
                        style: const TextStyle(color: Colors.white70),
                      ),
                      const SizedBox(height: 20),
                      GestureDetector(
                        onTap: () {
                          userDoc.set({
                            'count': count + 1,
                            'dhikr': selectedDhikr,
                          }, SetOptions(merge: true));
                        },
                        child: Container(
                          width: 165,
                          height: 165,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: gold,
                            border: Border.all(
                              color: const Color(0xFFFFE6A0),
                              width: 8,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.25),
                                blurRadius: 15,
                                offset: const Offset(0, 7),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.touch_app,
                              size: 65,
                              color: green,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 13),
                      Text(
                        so ? 'TAABO SI AAD U TIRISO' : 'TAP TO COUNT',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            so ? 'Hadafka' : 'Target',
                            style: const TextStyle(color: Colors.white),
                          ),
                          DropdownButton<int>(
                            value: [33, 100, 500, 1000].contains(target)
                                ? target
                                : 100,
                            dropdownColor: green,
                            style: const TextStyle(color: gold),
                            items: [33, 100, 500, 1000].map((number) {
                              return DropdownMenuItem(
                                value: number,
                                child: Text('$number'),
                              );
                            }).toList(),
                            onChanged: (value) {
                              if (value != null) {
                                userDoc.set({
                                  'target': value,
                                }, SetOptions(merge: true));
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: progress,
                        minHeight: 9,
                        backgroundColor: Colors.white24,
                        color: gold,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '$count / $target',
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () {
                    userDoc.set({'count': 0}, SetOptions(merge: true));
                  },
                  icon: const Icon(Icons.refresh),
                  label: Text(so ? 'Dib u bilow' : 'Reset counter'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------------- SETTINGS ----------------

class SettingsPage extends StatelessWidget {
  final bool isSomali;
  final bool darkMode;
  final Function(bool) onLanguageChanged;
  final Function(bool) onThemeChanged;

  const SettingsPage({
    super.key,
    required this.isSomali,
    required this.darkMode,
    required this.onLanguageChanged,
    required this.onThemeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final so = isSomali;

    return Scaffold(
      appBar: AppBar(title: Text(so ? 'Dejinta' : 'Settings')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Icon(Icons.settings_suggest, color: gold, size: 65),
          const SizedBox(height: 12),
          Center(
            child: Text(
              so ? 'Dejimaha App-ka' : 'App Preferences',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(height: 25),
          Card(
            child: SwitchListTile(
              secondary: const Icon(Icons.dark_mode, color: green),
              title: Text(so ? 'Muuqaal madow' : 'Dark mode'),
              subtitle: Text(
                so ? 'Beddel muuqaalka app-ka' : 'Change app appearance',
              ),
              value: darkMode,
              onChanged: onThemeChanged,
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.language, color: green),
              title: Text(so ? 'Luqadda' : 'Language'),
              subtitle: Text(isSomali ? 'Somali' : 'English'),
              trailing: DropdownButton<bool>(
                value: isSomali,
                items: const [
                  DropdownMenuItem(value: true, child: Text('Somali')),
                  DropdownMenuItem(value: false, child: Text('English')),
                ],
                onChanged: (value) {
                  if (value != null) onLanguageChanged(value);
                },
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline, color: green),
              title: Text(so ? 'Ku saabsan App-ka' : 'About the app'),
              subtitle: const Text('Digital Tasbeeh v1.0'),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------- PROFILE ----------------

class ProfilePage extends StatelessWidget {
  final bool isSomali;

  const ProfilePage({super.key, required this.isSomali});

  @override
  Widget build(BuildContext context) {
    final so = isSomali;
    final user = FirebaseAuth.instance.currentUser!;
    final userDoc = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid);

    return Scaffold(
      appBar: AppBar(title: Text(so ? 'Profile-kayga' : 'My Profile')),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: userDoc.snapshots(),
        builder: (context, snapshot) {
          final data = snapshot.data?.data() ?? {};
          final name = data['name'] as String? ?? user.displayName ?? 'User';
          final email = user.email ?? '';

          return ListView(
            padding: const EdgeInsets.all(22),
            children: [
              const SizedBox(height: 20),
              const CircleAvatar(
                radius: 58,
                backgroundColor: green,
                child: Icon(Icons.person, color: gold, size: 65),
              ),
              const SizedBox(height: 18),
              Center(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Center(
                child: Text(email, style: const TextStyle(color: Colors.grey)),
              ),
              const SizedBox(height: 35),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.person, color: green),
                  title: Text(so ? 'Magaca' : 'Name'),
                  subtitle: Text(name),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.email, color: green),
                  title: const Text('Email'),
                  subtitle: Text(email),
                ),
              ),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.verified_user, color: green),
                  title: Text(so ? 'Account' : 'Account'),
                  subtitle: Text(so ? 'Firebase account' : 'Firebase account'),
                ),
              ),
              const SizedBox(height: 25),
              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (dialogContext) {
                        return AlertDialog(
                          title: Text(so ? 'Ma hubtaa?' : 'Are you sure?'),
                          content: Text(
                            so
                                ? 'Ma rabtaa inaad account-ka ka baxdo?'
                                : 'Do you want to log out?',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () {
                                Navigator.pop(dialogContext, false);
                              },
                              child: Text(so ? 'Maya' : 'Cancel'),
                            ),
                            TextButton(
                              onPressed: () {
                                Navigator.pop(dialogContext, true);
                              },
                              child: Text(so ? 'Haa, bax' : 'Logout'),
                            ),
                          ],
                        );
                      },
                    );

                    if (confirm == true) {
                      await FirebaseAuth.instance.signOut();
                    }
                  },
                  icon: const Icon(Icons.logout),
                  label: Text(so ? 'Ka bax Account-ka' : 'Log out'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
