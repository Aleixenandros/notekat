// ignore_for_file: deprecated_member_use
import 'package:flutter/material.dart';

import '../../idiomas/gestor_idiomas.dart';

const _emoticonos = {
  'Caras': (
    Icons.emoji_emotions_outlined,
    '😀 😃 😄 😁 😆 😅 😂 🤣 😊 😇 🙂 🙃 😉 😌 😍 🥰 😘 😋 😜 🤪 🤨 🧐 🤓 😎 🥳 😏 😒 😔 😟 🙁 😣 😫 🥺 😢 😭 😤 😠 🤯 😳 🥵 🥶 😱 😨 🤔 🤭 🤫 😶 😐 😬 🙄 😴 🤤 🤢 🤧 🤒 🤠 😈 👻 💀 🤖 🎃 😺 😹 😻',
  ),
  'Gestos y personas': (
    Icons.waving_hand_outlined,
    '👋 🤚 ✋ 👌 🤏 ✌️ 🤞 🤟 🤘 🤙 👈 👉 👆 👇 ☝️ 👍 👎 ✊ 👊 👏 🙌 🤝 🙏 ✍️ 💪 🧠 👀 👂 👶 🧒 🧑 👩 👨 🧓 👮 👷 🧑‍💻 🧑‍🏫 🧑‍🍳 🧑‍🎨 🧑‍🚀 🧑‍⚕️ 🦸 💃 🕺 🏃 🚶 🧘 👪 🤷 🤦 🙋',
  ),
  'Naturaleza': (
    Icons.pets_outlined,
    '🐶 🐱 🐭 🐹 🐰 🦊 🐻 🐼 🐨 🐯 🦁 🐮 🐷 🐸 🐵 🐔 🐧 🐦 🦆 🦉 🐺 🐴 🦄 🐝 🦋 🐌 🐞 🐢 🐍 🐙 🐠 🐬 🐳 🌵 🌲 🌳 🌴 🌱 🌿 🍀 🍁 🍂 🌸 🌹 🌻 🌞 🌙 ⭐ ✨ ⚡ 🔥 🌈 ☀️ ☁️ ☔ ❄️ 🌊 🌍',
  ),
  'Comida': (
    Icons.restaurant_outlined,
    '🍎 🍐 🍊 🍋 🍌 🍉 🍇 🍓 🍒 🍑 🥭 🍍 🥝 🍅 🥑 🥦 🥕 🌽 🌶️ 🧄 🍞 🥐 🧀 🥚 🍳 🥓 🍗 🍔 🍟 🍕 🌮 🥗 🍝 🍜 🍣 🍤 🍦 🍩 🍪 🎂 🍫 🍬 🍿 ☕ 🍵 🥛 🍺 🍷 🥂',
  ),
  'Actividades y viajes': (
    Icons.sports_soccer_outlined,
    '⚽ 🏀 🏈 🎾 🏐 🎱 🏓 🥊 🏋️ 🚴 🏊 ⛷️ 🏆 🥇 🎯 🎮 🎲 🧩 🎨 🎭 🎬 🎤 🎧 🎸 🎹 🥁 🎉 🎁 🎈 🚗 🚕 🚌 🚑 🚒 🚲 🛵 🚆 ✈️ 🚀 ⛵ 🚢 ⛽ 🗺️ 🏖️ 🏔️ ⛺ 🏠 🏢 🏥 🏫 🏛️ ⛪',
  ),
  'Objetos': (
    Icons.lightbulb_outline,
    '💡 📱 💻 🖥️ 🖨️ ⌨️ 📷 🎥 📞 📺 ⏰ ⌛ 🔋 🔌 🔦 🕯️ 💰 💳 🧾 ⚖️ 🔧 🔨 ⚙️ 🧰 🧲 🔑 🔒 🔓 💊 🩺 🧪 🧹 🛒 📦 📫 ✉️ 📝 📄 📃 📊 📈 📉 📅 📌 📍 📎 📏 ✂️ 📁 📂 🗂️ 🗃️ 🗑️ 📚 📖 🔖 🏷️ 🖊️ 🖌️ 🔍',
  ),
  'Símbolos': (
    Icons.favorite_border,
    '❤️ 🧡 💛 💚 💙 💜 🖤 🤍 💔 💖 💯 ✅ ☑️ ✔️ ❌ ❎ ⭕ ❗ ❓ ⚠️ 🚫 ⛔ 🔴 🟠 🟡 🟢 🔵 🟣 ⚫ ⚪ 🟥 🟨 🟩 🟦 ➕ ➖ ➡️ ⬅️ ⬆️ ⬇️ 🔄 🔁 ▶️ ⏸️ ⏹️ 🔔 🔕 💬 💭 ♻️ 🏁 🚩 🆕 🆗 🆘 ℹ️ #️⃣',
  ),
};

Future<String?> elegirEmoticono(BuildContext context) => showDialog<String>(
  context: context,
  builder: (_) => const _DialogoEmoticonos(),
);

/// Botón que escribe un emoticono en la posición del cursor de [texto].
class BotonEmoticono extends StatelessWidget {
  const BotonEmoticono({super.key, required this.texto});
  final TextEditingController texto;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: t('Insertar emoticono'),
    icon: const Icon(Icons.emoji_emotions_outlined, size: 18),
    onPressed: () async {
      final emoticono = await elegirEmoticono(context);
      if (emoticono != null && context.mounted) {
        texto.value = conEmoticono(texto.value, emoticono);
      }
    },
  );
}

TextEditingValue conEmoticono(TextEditingValue valor, String emoticono) {
  final inicio = valor.selection.isValid
      ? valor.selection.start
      : valor.text.length;
  final fin = valor.selection.isValid ? valor.selection.end : inicio;
  return TextEditingValue(
    text: valor.text.replaceRange(inicio, fin, emoticono),
    selection: TextSelection.collapsed(offset: inicio + emoticono.length),
  );
}

class _DialogoEmoticonos extends StatefulWidget {
  const _DialogoEmoticonos();
  @override
  State<_DialogoEmoticonos> createState() => _EstadoDialogoEmoticonos();
}

class _EstadoDialogoEmoticonos extends State<_DialogoEmoticonos> {
  String _categoria = _emoticonos.keys.first;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(t('Insertar emoticono')),
    content: SizedBox(
      width: 400,
      height: 320,
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final entrada in _emoticonos.entries)
                Flexible(
                  child: IconButton(
                    tooltip: t(entrada.key),
                    visualDensity: VisualDensity.compact,
                    isSelected: entrada.key == _categoria,
                    color: entrada.key == _categoria
                        ? Theme.of(context).colorScheme.primary
                        : null,
                    icon: Icon(entrada.value.$1, size: 19),
                    onPressed: () => setState(() => _categoria = entrada.key),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: GridView.extent(
              key: ValueKey(_categoria),
              maxCrossAxisExtent: 46,
              children: [
                for (final emoticono in _emoticonos[_categoria]!.$2.split(' '))
                  InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => Navigator.pop(context, emoticono),
                    child: Center(
                      child: Text(
                        emoticono,
                        style: const TextStyle(fontSize: 23, height: 1.2),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(t('Cancelar')),
      ),
    ],
  );
}
