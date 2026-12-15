import 'package:flutter/material.dart';

import '../../app_scope.dart';
import '../../config/app_config.dart';
import '../../data/nano_banana_api.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _promptController = TextEditingController();
  bool _initialized = false;
  bool _obscure = true;
  bool _checking = false;
  double? _balance;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final settings = AppScope.of(context).settings;
      _keyController.text = settings.apiKey;
      _promptController.text = settings.aiPrompt;
    }
  }

  @override
  void dispose() {
    _keyController.dispose();
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _saveKey() async {
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await AppScope.of(context).settings.setApiKey(_keyController.text);
      if (!mounted) return;
      setState(() {
        _balance = null;
        _error = null;
      });
      _snack('Ключ сохранён на этом устройстве.');
    } catch (error) {
      _snack('$error');
    }
  }

  Future<void> _checkBalance() async {
    final scope = AppScope.of(context);
    if (!scope.settings.hasApiKey) {
      setState(() => _error = 'Сначала укажите API-ключ.');
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _checking = true;
      _error = null;
    });

    try {
      final balance = await scope.api.fetchBalance();
      if (mounted) setState(() => _balance = balance);
    } on NanoBananaException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (error) {
      if (mounted) setState(() => _error = 'Ошибка проверки: $error');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _clearKey() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удалить ключ?'),
        content: const Text(
          'ИИ-редактор и AI-генерация перестанут работать, пока вы не добавите ключ снова.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await AppScope.of(context).settings.setApiKey('');
      if (!mounted) return;
      _keyController.clear();
      setState(() {
        _balance = null;
        _error = null;
      });
      _snack('Ключ удалён.');
    } catch (error) {
      _snack('$error');
    }
  }

  Future<void> _toggleAi(bool value) async {
    try {
      await AppScope.of(context).settings.setAiEnabled(value);
      if (mounted) setState(() {});
    } catch (error) {
      _snack('$error');
    }
  }

  Future<void> _savePrompt() async {
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await AppScope.of(context).settings.setAiPrompt(_promptController.text);
      if (!mounted) return;
      _promptController.text = AppScope.of(context).settings.aiPrompt;
      _snack('Промпт сохранён.');
    } catch (error) {
      _snack('$error');
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = AppScope.of(context).settings;

    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            'PlusVibe API',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Каждый пользователь сохраняет свой ключ. Ключ создаётся в личном '
            'кабинете plusvibeapi.ru и хранится здесь в зашифрованном виде.',
            style: theme.textTheme.bodySmall?.copyWith(color: Colors.white54),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _keyController,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.visiblePassword,
            decoration: InputDecoration(
              labelText: 'API-ключ',
              hintText: 'sk-pv-…',
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscure = !_obscure),
                tooltip: _obscure ? 'Показать' : 'Скрыть',
                icon: Icon(
                  _obscure ? Icons.visibility_outlined : Icons.visibility_off,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _saveKey,
            child: const Text('Сохранить ключ'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _checking ? null : _checkBalance,
            icon: _checking
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.account_balance_wallet_outlined),
            label: Text(_checking ? 'Проверяем…' : 'Проверить баланс'),
          ),
          if (_balance != null) ...[
            const SizedBox(height: 12),
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.savings_outlined),
                title: const Text('Баланс'),
                trailing: Text(
                  '${_balance!.toStringAsFixed(2).replaceAll('.', ',')} \u20BD',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error_outline, color: theme.colorScheme.error),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 28),
          Text(
            'AI генерация',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Если включено и подключён API-ключ, после съёмки фото автоматически '
            'обрабатывается по промпту через Nano Banana 3. Сохраняется только '
            'обработанное фото. При AI-генерации приложение не показывает '
            'уведомлений и индикаторов.',
            style: theme.textTheme.bodySmall?.copyWith(color: Colors.white54),
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: settings.aiEnabled,
            onChanged: _toggleAi,
            title: const Text('AI генерация'),
            subtitle: Text(
              settings.aiCaptureActive
                  ? 'Активна: съёмка с AI-обработкой'
                  : settings.aiEnabled
                  ? 'Включена, но нужен API-ключ'
                  : 'Выключена: обычная съёмка',
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _promptController,
            minLines: 3,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Промпт для AI-генерации',
              hintText: 'Опишите, как обработать фото…',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.tonal(
            onPressed: _savePrompt,
            child: const Text('Сохранить промпт'),
          ),
          const SizedBox(height: 28),
          Text(
            'Модель',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.auto_awesome),
              title: const Text(AppConfig.imageModel),
              subtitle: Text(
                'Генерация и редактирование изображений Google\n'
                '${AppConfig.priceNote}',
              ),
            ),
          ),
          const SizedBox(height: 22),
          Text(
            'Как это работает',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          const _Bullet(
            'Обычный режим: снимок сохраняется в приложении и в галерее Android.',
          ),
          const _Bullet(
            'AI-генерация: снимок отправляется в Nano Banana 3 с вашим промптом, '
            'сохраняется только результат.',
          ),
          const _Bullet(
            'AI-генерация работает, только когда включён переключатель и '
            'указан API-ключ.',
          ),
          const _Bullet(
            'Оплата списывается с баланса PlusVibe только за успешную генерацию.',
          ),
          const SizedBox(height: 28),
          TextButton.icon(
            onPressed: _clearKey,
            icon: const Icon(Icons.delete_outline),
            label: const Text('Удалить ключ'),
          ),
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('•  ', style: TextStyle(color: Colors.white54)),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Colors.white70, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
