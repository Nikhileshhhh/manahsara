import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';
import 'dart:ui';
import '../providers/auth_provider.dart';
import '../providers/mood_provider.dart';

/// Profile/Settings Screen - Mindwell Style
/// Features: Profile card, Settings groups with toggles, Logout
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // Toggle states
  bool _dailyCheckIn = true;
  bool _meditationAlerts = false;
  bool _appLock = true;
  bool _anonymousMode = false;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final userName = auth.user?.name ?? 'User';
    
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Stack(
        children: [
          // Ambient Background
          _buildAmbientBackground(),
          
          // Main Content
          Column(
            children: [
              // Header
              _buildHeader(),
              
              // Scrollable Content
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 16),
                      
                      // Profile Card
                      _buildProfileCard(userName)
                          .animate()
                          .fadeIn(duration: 500.ms)
                          .slideY(begin: 0.1),
                      
                      const SizedBox(height: 24),
                      
                      // General Section
                      _buildSection(
                        'GENERAL',
                        [

                          _buildSettingItem(
                            icon: Icons.language,
                            iconColor: const Color(0xFFF472B6),
                            iconBgColor: const Color(0xFFF472B6).withOpacity(0.2),
                            title: 'Language',
                            value: 'English',
                            showDivider: false,
                          ),
                        ],
                      ).animate().fadeIn(duration: 500.ms, delay: 100.ms),
                      
                      const SizedBox(height: 24),
                      
                      // Notifications Section
                      _buildSection(
                        'NOTIFICATIONS',
                        [
                          _buildToggleItem(
                            icon: Icons.notifications_active,
                            iconColor: const Color(0xFFFBBF24),
                            iconBgColor: const Color(0xFFFBBF24).withOpacity(0.2),
                            title: 'Daily Check-in',
                            subtitle: 'Receive reminders at 8:00 PM',
                            value: _dailyCheckIn,
                            onChanged: (v) => setState(() => _dailyCheckIn = v),
                          ),
                          _buildToggleItem(
                            icon: Icons.self_improvement,
                            iconColor: const Color(0xFF34D399),
                            iconBgColor: const Color(0xFF34D399).withOpacity(0.2),
                            title: 'Meditation Alerts',
                            value: _meditationAlerts,
                            onChanged: (v) => setState(() => _meditationAlerts = v),
                            showDivider: false,
                          ),
                        ],
                      ).animate().fadeIn(duration: 500.ms, delay: 200.ms),
                      
                      const SizedBox(height: 24),
                      
                      // Privacy Section
                      _buildSection(
                        'PRIVACY & SECURITY',
                        [
                          _buildToggleItem(
                            icon: Icons.lock,
                            iconColor: const Color(0xFF60A5FA),
                            iconBgColor: const Color(0xFF60A5FA).withOpacity(0.2),
                            title: 'App Lock',
                            subtitle: 'Biometric authentication',
                            value: _appLock,
                            onChanged: (v) => setState(() => _appLock = v),
                          ),
                          _buildToggleItem(
                            icon: Icons.visibility_off,
                            iconColor: const Color(0xFF9CA3AF),
                            iconBgColor: const Color(0xFF9CA3AF).withOpacity(0.2),
                            title: 'Anonymous Mode',
                            value: _anonymousMode,
                            onChanged: (v) => setState(() => _anonymousMode = v),
                          ),
                          _buildSettingItem(
                            icon: Icons.download,
                            iconColor: const Color(0xFF2DD4BF),
                            iconBgColor: const Color(0xFF2DD4BF).withOpacity(0.2),
                            title: 'Export Data',
                            subtitle: 'PDF or CSV format',
                            showDivider: false,
                          ),
                        ],
                      ).animate().fadeIn(duration: 500.ms, delay: 300.ms),
                      
                      const SizedBox(height: 32),
                      
                      // Logout Button
                      _buildLogoutButton()
                          .animate()
                          .fadeIn(duration: 500.ms, delay: 400.ms),
                      
                      const SizedBox(height: 24),
                      
                      // Footer
                      _buildFooter()
                          .animate()
                          .fadeIn(duration: 500.ms, delay: 500.ms),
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

  /// Ambient background blobs
  Widget _buildAmbientBackground() {
    return Stack(
      children: [
        Positioned(
          top: -MediaQuery.of(context).size.height * 0.1,
          left: -MediaQuery.of(context).size.width * 0.1,
          child: Container(
            width: 500,
            height: 500,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  const Color(0xFF2B2BEE).withOpacity(0.2),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -MediaQuery.of(context).size.height * 0.1,
          right: -MediaQuery.of(context).size.width * 0.1,
          child: Container(
            width: 400,
            height: 400,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  const Color(0xFF7C3AED).withOpacity(0.2),
                  Colors.transparent,
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Header with back button
  Widget _buildHeader() {
    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: EdgeInsets.only(
            top: MediaQuery.of(context).padding.top + 8,
            left: 16,
            right: 16,
            bottom: 8,
          ),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor.withOpacity(0.8),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: Icon(
                  Icons.arrow_back_ios_new,
                  color: Theme.of(context).iconTheme.color!.withOpacity(0.9),
                  size: 22,
                ),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              Expanded(
                child: Text(
                  'Settings',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).textTheme.titleLarge?.color,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              const SizedBox(width: 40), // Balance for back button
            ],
          ),
        ),
      ),
    );
  }

  /// Profile Card with avatar and streak
  Widget _buildProfileCard(String userName) {
    final streak = context.watch<MoodProvider>().getCurrentStreak();
    
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.03),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: Colors.white.withOpacity(0.08),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 20,
              ),
            ],
          ),
          child: Column(
            children: [
              // Top gradient line
              Container(
                height: 2,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.transparent,
                      const Color(0xFF2B2BEE),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
              
              // Avatar
              Stack(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          const Color(0xFF2B2BEE).withOpacity(0.5),
                          const Color(0xFF8B5CF6).withOpacity(0.5),
                        ],
                      ),
                    ),
                    child: Container(
                      width: 100,
                      height: 100,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF1C1C2E),
                          width: 4,
                        ),
                        image: DecorationImage(
                          image: NetworkImage(
                            'https://ui-avatars.com/api/?name=${Uri.encodeComponent(userName)}&size=200&background=2B2BEE&color=fff',
                          ),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                  // Edit button
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: GestureDetector(
                      onTap: () => _showEditNameDialog(userName),
                      child: Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2B2BEE),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFF1C1C2E),
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.2),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.edit,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 20),
              
              // Name
              Text(
                userName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.3,
                ),
              ),
              
              const SizedBox(height: 8),
              
              // Streak Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF2B2BEE).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFF2B2BEE).withOpacity(0.2),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.local_fire_department,
                      color: const Color(0xFF2B2BEE).withOpacity(0.9),
                      size: 16,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$streak Day Streak',
                      style: TextStyle(
                        color: const Color(0xFF2B2BEE).withOpacity(0.9),
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              
              const SizedBox(height: 20),
              
              // Manage Account Button
              Container(
                width: double.infinity,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withOpacity(0.05),
                  ),
                ),
                child: TextButton(
                  onPressed: () {},
                  child: Text(
                    'Manage Account',
                    style: TextStyle(
                      color: Theme.of(context).textTheme.bodyLarge?.color,
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Show edit name dialog
  void _showEditNameDialog(String currentName) {
    final controller = TextEditingController(text: currentName);
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C2E).withOpacity(0.95),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Edit Name',
          style: TextStyle(color: Colors.white),
        ),
        content: TextField(
          controller: controller,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: 'Enter your name',
            hintStyle: TextStyle(color: Colors.white.withOpacity(0.5)),
            enabledBorder: UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.white.withOpacity(0.2)),
            ),
            focusedBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: Color(0xFF2B2BEE)),
            ),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(
              'Cancel',
              style: TextStyle(color: Colors.white.withOpacity(0.6)),
            ),
          ),
          TextButton(
            onPressed: () {
              if (controller.text.isNotEmpty) {
                context.read<AuthProvider>().updateName(controller.text.trim());
                Navigator.pop(context);
              }
            },
            child: const Text(
              'Save',
              style: TextStyle(color: Color(0xFF2B2BEE), fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  /// Show appearance dialog
  void _showAppearanceDialog(BuildContext context) {
    final auth = context.read<AuthProvider>();
    final isDark = auth.user?.preferences.darkMode ?? false;
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).cardTheme.color,
        title: Text('Appearance', style: Theme.of(context).textTheme.titleLarge),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.light_mode, color: Colors.orange),
              title: Text('Light Mode', style: Theme.of(context).textTheme.bodyLarge),
              trailing: !isDark ? const Icon(Icons.check, color: Color(0xFF2B2BEE)) : null,
              onTap: () {
                final newPrefs = auth.user!.preferences.copyWith(darkMode: false);
                auth.updatePreferences(newPrefs);
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.dark_mode, color: Color(0xFF818CF8)),
              title: Text('Dark Mode', style: Theme.of(context).textTheme.bodyLarge),
              trailing: isDark ? const Icon(Icons.check, color: Color(0xFF2B2BEE)) : null,
              onTap: () {
                final newPrefs = auth.user!.preferences.copyWith(darkMode: true);
                auth.updatePreferences(newPrefs);
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Settings Section with title and items
  Widget _buildSection(String title, List<Widget> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 8),
          child: Text(
            title,
            style: TextStyle(
              color: const Color(0xFF9D9DB9),
              fontSize: 11,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.03),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withOpacity(0.08),
                ),
              ),
              child: Column(children: items),
            ),
          ),
        ),
      ],
    );
  }

  /// Regular setting item with value and chevron
  Widget _buildSettingItem({
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    String? subtitle,
    String? value,
    bool showDivider = true,
    VoidCallback? onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        border: showDivider
            ? Border(
                bottom: BorderSide(
                  color: Colors.white.withOpacity(0.05),
                ),
              )
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap ?? () {},
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Icon
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: iconBgColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: iconColor, size: 20),
                ),
                const SizedBox(width: 16),
                // Content
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: Theme.of(context).textTheme.bodyLarge?.color,
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: const Color(0xFF9D9DB9),
                            fontSize: 12,
                          ),
                        ),
                    ],
                  ),
                ),
                // Value and Chevron
                if (value != null)
                  Row(
                    children: [
                      Text(
                        value,
                        style: TextStyle(
                          color: const Color(0xFF9D9DB9),
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ),
                Icon(
                  Icons.chevron_right,
                  color: const Color(0xFF9D9DB9),
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Toggle setting item
  Widget _buildToggleItem({
    required IconData icon,
    required Color iconColor,
    required Color iconBgColor,
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    bool showDivider = true,
  }) {
    return Container(
      decoration: BoxDecoration(
        border: showDivider
            ? Border(
                bottom: BorderSide(
                  color: Colors.white.withOpacity(0.05),
                ),
              )
            : null,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            // Icon
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 16),
            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: Theme.of(context).textTheme.bodyLarge?.color,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: const Color(0xFF9D9DB9),
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
            // Toggle Switch
            Switch(
              value: value,
              onChanged: onChanged,
              activeColor: const Color(0xFF2B2BEE),
              activeTrackColor: const Color(0xFF2B2BEE),
              inactiveThumbColor: Colors.grey[400],
              inactiveTrackColor: const Color(0xFF282839),
            ),
          ],
        ),
      ),
    );
  }

  /// Logout button
  Widget _buildLogoutButton() {
    final auth = context.read<AuthProvider>();
    
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          height: 48,
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.03),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: Colors.white.withOpacity(0.08),
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () async {
                await auth.signOut();
                if (mounted) {
                  Navigator.of(context).pushNamedAndRemoveUntil(
                    '/auth',
                    (route) => false,
                  );
                }
              },
              borderRadius: BorderRadius.circular(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.logout,
                    color: const Color(0xFFF87171),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Log Out',
                    style: TextStyle(
                      color: Color(0xFFF87171),
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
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

  /// Footer with version info
  Widget _buildFooter() {
    return Column(
      children: [
        Text(
          'ManahSara v1.0.0',
          style: TextStyle(
            color: const Color(0xFF565675),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Made with ❤️ for your mind',
          style: TextStyle(
            color: const Color(0xFF565675),
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}
