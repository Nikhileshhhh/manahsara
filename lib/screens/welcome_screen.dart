import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'dart:ui';
import 'dart:math' as math;

/// Welcome Screen - Mindwell Style
/// Dark theme with glassmorphism, ambient glow, and calming design
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late AnimationController _floatController;
  
  @override
  void initState() {
    super.initState();
    
    // Pulse animation for glow
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);
    
    // Float animation for orb
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _floatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101022),
      body: Stack(
        children: [
          // Ambient Background Glow Blobs
          _buildAmbientGlow(),
          
          // Main Content
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Top Navigation
                        _buildTopNav()
                            .animate()
                            .fadeIn(duration: 600.ms, delay: 200.ms)
                            .slideY(begin: -0.2, end: 0),
                        
                        // Main Content Area
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const SizedBox(height: 40),
                              
                              // Hero Visual (Orb)
                              _buildHeroOrb(),
                              
                              const SizedBox(height: 48),
                              
                              // Text Content
                              _buildTextContent(),
                              
                              const SizedBox(height: 40),
                            ],
                          ),
                        ),
                        
                        // Bottom Action Area
                        _buildBottomActions(context)
                            .animate()
                            .fadeIn(duration: 800.ms, delay: 800.ms)
                            .slideY(begin: 0.3, end: 0),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Ambient glow background with animated blur blobs
  Widget _buildAmbientGlow() {
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, child) {
        final pulseValue = 0.8 + (_pulseController.value * 0.4);
        return Stack(
          children: [
            // Top-left glow blob
            Positioned(
              top: -150,
              left: -150,
              child: Transform.scale(
                scale: pulseValue,
                child: Container(
                  width: 400,
                  height: 400,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFF2B2BEE).withOpacity(0.35),
                        const Color(0xFF101022).withOpacity(0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Bottom-right glow blob
            Positioned(
              bottom: 100,
              right: -150,
              child: Transform.scale(
                scale: 1.2 - (_pulseController.value * 0.2),
                child: Container(
                  width: 350,
                  height: 350,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFF642BEE).withOpacity(0.2),
                        const Color(0xFF101022).withOpacity(0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Top navigation bar
  Widget _buildTopNav() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'ManahSara',
            style: TextStyle(
              color: Colors.white.withOpacity(0.9),
              fontSize: 18,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  /// Hero visual orb with floating and pulsing animations
  Widget _buildHeroOrb() {
    return AnimatedBuilder(
      animation: Listenable.merge([_pulseController, _floatController]),
      builder: (context, child) {
        final floatOffset = math.sin(_floatController.value * math.pi * 2) * 6;
        final glowIntensity = 0.15 + (_pulseController.value * 0.1);
        
        return Transform.translate(
          offset: Offset(0, floatOffset),
          child: Container(
            width: 250,
            height: 250,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF2B2BEE).withOpacity(glowIntensity),
                  blurRadius: 60,
                  spreadRadius: 15,
                ),
              ],
            ),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withOpacity(0.12),
                    Colors.white.withOpacity(0.02),
                  ],
                ),
              ),
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1A1A2E),
                ),
                child: ClipOval(
                  child: _buildOrbContent(),
                ),
              ),
            ),
          ),
        );
      },
    )
        .animate()
        .fadeIn(duration: 1000.ms)
        .scale(
          begin: const Offset(0.85, 0.85), 
          end: const Offset(1, 1), 
          duration: 800.ms, 
          curve: Curves.easeOutBack
        );
  }

  /// Orb content with marble sphere and wooden stand
  Widget _buildOrbContent() {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.2, -0.3),
          radius: 1.2,
          colors: [
            const Color(0xFF5A7A9A),
            const Color(0xFF4A6A8A),
            const Color(0xFF3A5A7A),
            const Color(0xFF2A4A6A),
          ],
        ),
      ),
      child: Stack(
        children: [
          // Marble sphere
          Positioned(
            top: 45,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.3, -0.4),
                    radius: 0.9,
                    colors: [
                      const Color(0xFFC8D4E0),
                      const Color(0xFFA8B8C8),
                      const Color(0xFF8898A8),
                      const Color(0xFF687888),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.3),
                      blurRadius: 15,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    // Marble veins/swirls
                    Positioned(
                      top: 25,
                      left: 20,
                      child: Container(
                        width: 50,
                        height: 30,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          gradient: LinearGradient(
                            colors: [
                              Colors.white.withOpacity(0.15),
                              Colors.white.withOpacity(0.05),
                              Colors.white.withOpacity(0.0),
                            ],
                          ),
                        ),
                      ),
                    ),
                    // Highlight
                    Positioned(
                      top: 15,
                      left: 30,
                      child: Container(
                        width: 25,
                        height: 15,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: Colors.white.withOpacity(0.25),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          
          // Wooden stand/base
          Positioned(
            bottom: 50,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 70,
                height: 22,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFD4A574),
                      Color(0xFFB8956A),
                      Color(0xFF9A7A55),
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Text content section with staggered animations
  Widget _buildTextContent() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Main headline - line 1
        Text(
          'Breathe in.',
          style: TextStyle(
            color: Colors.white,
            fontSize: 36,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.5,
            height: 1.2,
            shadows: [
              Shadow(
                color: Colors.black.withOpacity(0.5),
                offset: const Offset(0, 4),
                blurRadius: 15,
              ),
            ],
          ),
          textAlign: TextAlign.center,
        )
            .animate()
            .fadeIn(duration: 700.ms, delay: 400.ms)
            .slideY(begin: 0.3, end: 0),
        
        const SizedBox(height: 8),
        
        // Main headline - line 2
        Text(
          'You are safe here.',
          style: TextStyle(
            color: Colors.white.withOpacity(0.9),
            fontSize: 36,
            fontWeight: FontWeight.bold,
            letterSpacing: -0.5,
            height: 1.2,
          ),
          textAlign: TextAlign.center,
        )
            .animate()
            .fadeIn(duration: 700.ms, delay: 550.ms)
            .slideY(begin: 0.3, end: 0),
        
        const SizedBox(height: 24),
        
        // Subtitle
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Your daily space for reflection, clarity, and unconditional support.',
            style: TextStyle(
              color: Colors.white.withOpacity(0.5),
              fontSize: 16,
              fontWeight: FontWeight.w300,
              height: 1.5,
              letterSpacing: 0.2,
            ),
            textAlign: TextAlign.center,
          ),
        )
            .animate()
            .fadeIn(duration: 700.ms, delay: 700.ms)
            .slideY(begin: 0.2, end: 0),
      ],
    );
  }

  /// Bottom action area with glassmorphism card
  Widget _buildBottomActions(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            decoration: BoxDecoration(
              color: const Color(0xFF101022).withOpacity(0.6),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Colors.white.withOpacity(0.05),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.4),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Primary Action Button
                _buildPrimaryButton(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Primary "Start a conversation" button
  Widget _buildPrimaryButton(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          Navigator.of(context).pushReplacementNamed('/auth');
        },
        borderRadius: BorderRadius.circular(16),
        splashColor: Colors.white.withOpacity(0.1),
        highlightColor: Colors.white.withOpacity(0.05),
        child: Ink(
          height: 56,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color(0xFF3B3BFF),
                Color(0xFF2B2BEE),
              ],
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF2B2BEE).withOpacity(0.35),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.chat_bubble_rounded,
                color: Colors.white,
                size: 22,
              ),
              const SizedBox(width: 12),
              const Text(
                'Login to start a conversation',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ),
    )
        .animate(onPlay: (controller) => controller.repeat(reverse: true))
        .shimmer(
          delay: 2500.ms,
          duration: 1500.ms,
          color: Colors.white.withOpacity(0.08),
        );
  }
}
