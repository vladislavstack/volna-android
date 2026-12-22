import 'package:flutter/material.dart';
import 'telegram_service.dart';

class VolnaAuthFlow extends StatefulWidget {
  final TelegramService tgService;
  const VolnaAuthFlow({super.key, required this.tgService});

  @override
  State<VolnaAuthFlow> createState() => _VolnaAuthFlowState();
}

class _VolnaAuthFlowState extends State<VolnaAuthFlow> {
  bool _showOnboarding = true;
  int _pageIndex = 0;
  final PageController _pageCtrl = PageController();

  String _selectedCountry = 'Россия';
  String _countryCode = '+7';
  final TextEditingController _phoneCtrl = TextEditingController();
  final TextEditingController _codeCtrl = TextEditingController();
  final TextEditingController _pwdCtrl = TextEditingController();

  final List<Map<String, dynamic>> _slides = [
    {'icon': Icons.waves, 'title': 'Volna', 'desc': 'Самый быстрый неоновый клиент.\nБесплатный и безопасный.'},
    {'icon': Icons.speed, 'title': 'Быстрый', 'desc': 'Volna доставляет сообщения быстрее\nлюбого другого приложения.'},
    {'icon': Icons.card_giftcard, 'title': 'Уникальный', 'desc': 'Эксклюзивные авторские открытки\nи неоновый стиль общения.'},
    {'icon': Icons.all_inclusive, 'title': 'Мощный', 'desc': 'Безлимитное облачное хранилище\nдля ваших чатов и медиафайлов.'},
    {'icon': Icons.shield_outlined, 'title': 'Безопасный', 'desc': 'Volna защищает вашу переписку\nпротоколом шифрования Telegram.'},
  ];

  void _confirmPhoneDialog() {
    final fullPhone = '$_countryCode${_phoneCtrl.text.trim()}';
    if (_phoneCtrl.text.trim().length < 5) return;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF131622),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: Color(0xFF00F5D4), width: 1),
        ),
        title: const Text('Правильно ли указан номер?', style: TextStyle(fontSize: 15, color: Colors.white60)),
        content: Text(
          fullPhone,
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF00F5D4)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Изменить', style: TextStyle(color: Color(0xFFB5179E))),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              widget.tgService.sendPhoneNumber(fullPhone);
            },
            child: const Text('Да', style: TextStyle(color: Color(0xFF00F5D4), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.tgService,
      builder: (context, _) {
        final state = widget.tgService.authState;

        if (_showOnboarding && (state == 'wait_phone' || state == 'loading')) {
          return _buildOnboarding();
        }
        if (state == 'wait_code' || state == 'wait_email_code') {
          return _buildCodeScreen(isEmail: state == 'wait_email_code');
        }
        if (state == 'wait_password') {
          return _buildPasswordScreen();
        }
        return _buildPhoneScreen(isLoading: state == 'loading');
      },
    );
  }

  Widget _buildOnboarding() {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView.builder(
                controller: _pageCtrl,
                onPageChanged: (i) => setState(() => _pageIndex = i),
                itemCount: _slides.length,
                itemBuilder: (context, i) {
                  final s = _slides[i];
                  return Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(28),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFF131622),
                            border: Border.all(color: const Color(0xFF00F5D4), width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF00F5D4).withValues(alpha: 0.3),
                                blurRadius: 30,
                              ),
                            ],
                          ),
                          child: Icon(s['icon'] as IconData, size: 70, color: const Color(0xFF00F5D4)),
                        ),
                        const SizedBox(height: 36),
                        Text(
                          s['title'] as String,
                          style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          s['desc'] as String,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 15, color: Colors.white60, height: 1.4),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                _slides.length,
                (i) => Container(
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  width: _pageIndex == i ? 18 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: _pageIndex == i ? const Color(0xFF00F5D4) : Colors.white24,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => setState(() => _showOnboarding = false),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF00F5D4),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: const Text('Начать общение', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhoneScreen({required bool isLoading}) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF00F5D4)),
          onPressed: () => setState(() => _showOnboarding = true),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF00F5D4),
        foregroundColor: Colors.black,
        onPressed: isLoading ? null : _confirmPhoneDialog,
        child: const Icon(Icons.arrow_forward),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('Номер телефона', style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            const Text(
              'Проверьте код страны и введите свой номер телефона.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white60, fontSize: 14),
            ),
            const SizedBox(height: 28),
            if (widget.tgService.errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(widget.tgService.errorMessage!, style: const TextStyle(color: Colors.redAccent)),
              ),
            InkWell(
              onTap: () {
                setState(() {
                  if (_countryCode == '+7') {
                    _selectedCountry = 'Беларусь';
                    _countryCode = '+375';
                  } else if (_countryCode == '+375') {
                    _selectedCountry = 'Казахстан';
                    _countryCode = '+7';
                  } else {
                    _selectedCountry = 'Россия';
                    _countryCode = '+7';
                  }
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFF131622),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFB5179E).withValues(alpha: 0.6)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(_selectedCountry, style: const TextStyle(fontSize: 16, color: Colors.white)),
                    const Icon(Icons.chevron_right, color: Color(0xFF00F5D4)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF131622),
                borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF00F5D4), width: 1.5),
            ),
            child: Row(
              children: [
                Text(_countryCode, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF00F5D4))),
                const SizedBox(width: 12),
                Container(width: 1, height: 24, color: Colors.white24),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _phoneCtrl,
                    keyboardType: TextInputType.phone,
                    style: const TextStyle(fontSize: 18, color: Colors.white),
                    decoration: const InputDecoration(
                      hintText: '999 000 00 00',
                      hintStyle: TextStyle(color: Colors.white24),
                      border: InputBorder.none,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (isLoading) ...[
            const SizedBox(height: 24),
            const CircularProgressIndicator(color: Color(0xFF00F5D4)),
          ],
        ],
      ),
    ),
  );
}

  Widget _buildCodeScreen({required bool isEmail}) {
    final codeStr = _codeCtrl.text;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF00F5D4)),
          onPressed: () {
            _codeCtrl.clear();
            widget.tgService.resetToPhone();
          },
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(isEmail ? Icons.mark_email_unread_outlined : Icons.sms_outlined, size: 68, color: const Color(0xFF00F5D4)),
            const SizedBox(height: 20),
            Text(
              isEmail ? 'Проверьте почту' : 'Введите код',
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Text(
              isEmail
                  ? 'Введите код, который пришёл на почту\n${widget.tgService.emailPattern ?? ''}'
                  : 'Мы отправили код подтверждения в Telegram\nна номер $_countryCode${_phoneCtrl.text}',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white60, fontSize: 14),
            ),
            const SizedBox(height: 28),
            if (widget.tgService.errorMessage != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(widget.tgService.errorMessage!, style: const TextStyle(color: Colors.redAccent)),
              ),
            Stack(
              alignment: Alignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (i) {
                    final char = i < codeStr.length ? codeStr[i] : '';
                    final isCurrent = i == codeStr.length;
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      width: 48,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFF131622),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isCurrent ? const Color(0xFF00F5D4) : const Color(0xFFB5179E).withValues(alpha: 0.5),
                          width: isCurrent ? 2 : 1,
                        ),
                      ),
                      child: Text(char, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: Colors.white)),
                    );
                  }),
                ),
                Opacity(
                  opacity: 0,
                  child: TextField(
                    controller: _codeCtrl,
                    autofocus: true,
                    maxLength: 5,
                    keyboardType: TextInputType.number,
                    onChanged: (val) {
                      setState(() {});
                      if (val.length == 5) {
                        if (isEmail) {
                          widget.tgService.sendEmailCode(val);
                        } else {
                          widget.tgService.sendAuthCode(val);
                        }
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            TextButton(
              onPressed: () => widget.tgService.resendAuthCode(),
              child: const Text('Отправить код заново', style: TextStyle(color: Color(0xFFB5179E))),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPasswordScreen() {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.lock_outline, size: 68, color: Color(0xFFB5179E)),
            const SizedBox(height: 16),
            const Text('Облачный пароль', textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 24),
            TextField(
              controller: _pwdCtrl,
              obscureText: true,
              decoration: InputDecoration(
                hintText: 'Введите пароль 2FA',
                filled: true,
                fillColor: const Color(0xFF131622),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => widget.tgService.sendPassword(_pwdCtrl.text),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00F5D4),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: const Text('ВОЙТИ В VOLNA', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPasswordScreen() {
    return Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.lock_outline, size: 68, color: Color(0xFFB5179E)),
            const SizedBox(height: 16),
            const Text('Облачный пароль', textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 24),
            TextField(
              controller: _pwdCtrl,
              obscureText: true,
              decoration: InputDecoration(
                hintText: 'Введите пароль 2FA',
                filled: true,
                fillColor: const Color(0xFF131622),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => widget.tgService.sendPassword(_pwdCtrl.text),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF00F5D4),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: const Text('ВОЙТИ В VOLNA', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }
}