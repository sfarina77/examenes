import 'package:flutter/material.dart';

// ✨ Calculadora numérica simple — Fase 1 del pedido del carrito.
// Por ahora es solo una calculadora de bolsillo (sumar, restar, multiplicar,
// dividir) para que el socio pueda calcular su cuenta mientras pide bebidas
// o comida al carrito. La Fase 2 (menú + comandas que se pagan al final) se
// construye sobre esto más adelante.
void mostrarCalculadora(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _CalculadoraSheet(),
  );
}

class _CalculadoraSheet extends StatefulWidget {
  const _CalculadoraSheet();

  @override
  State<_CalculadoraSheet> createState() => _CalculadoraSheetState();
}

class _CalculadoraSheetState extends State<_CalculadoraSheet> {
  String _pantalla = '0';
  double? _acumulado;
  String? _operador;
  bool _esperandoSiguiente = false;

  static const _verde = Color(0xFF2C5545);

  void _presionarNumero(String n) {
    setState(() {
      if (_esperandoSiguiente || _pantalla == '0') {
        _pantalla = n;
        _esperandoSiguiente = false;
      } else {
        _pantalla += n;
      }
    });
  }

  void _presionarPunto() {
    setState(() {
      if (_esperandoSiguiente) {
        _pantalla = '0.';
        _esperandoSiguiente = false;
      } else if (!_pantalla.contains('.')) {
        _pantalla += '.';
      }
    });
  }

  String _aTexto(double v) {
    if (v == v.roundToDouble() && v.abs() < 1e12) return v.toInt().toString();
    return v.toString();
  }

  void _aplicarOperador(String op) {
    setState(() {
      final actual = double.tryParse(_pantalla) ?? 0;
      if (_acumulado == null) {
        _acumulado = actual;
      } else if (!_esperandoSiguiente) {
        _acumulado = _calcular(_acumulado!, actual, _operador!);
      }
      _operador = op;
      _esperandoSiguiente = true;
      _pantalla = _aTexto(_acumulado!);
    });
  }

  double _calcular(double a, double b, String op) {
    switch (op) {
      case '+': return a + b;
      case '−': return a - b;
      case '×': return a * b;
      case '÷': return b == 0 ? 0 : a / b;
      default: return b;
    }
  }

  void _igual() {
    setState(() {
      if (_acumulado == null || _operador == null) return;
      final actual = double.tryParse(_pantalla) ?? 0;
      final resultado = _calcular(_acumulado!, actual, _operador!);
      _pantalla = _aTexto(resultado);
      _acumulado = null;
      _operador = null;
      _esperandoSiguiente = true;
    });
  }

  void _limpiar() {
    setState(() {
      _pantalla = '0';
      _acumulado = null;
      _operador = null;
      _esperandoSiguiente = false;
    });
  }

  void _borrarUltimo() {
    setState(() {
      if (_pantalla.length <= 1 || _esperandoSiguiente) {
        _pantalla = '0';
      } else {
        _pantalla = _pantalla.substring(0, _pantalla.length - 1);
      }
    });
  }

  Widget _boton(String label, {Color? bg, Color? fg, VoidCallback? onTap}) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: AspectRatio(
          aspectRatio: 1.3,
          child: Material(
            color: bg ?? Colors.grey.shade100,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: fg ?? Colors.grey.shade800,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.calculate_outlined, color: _verde),
                const SizedBox(width: 8),
                const Text('Calculadora', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                const Spacer(),
                IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
              ],
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
              alignment: Alignment.centerRight,
              child: Text(
                _pantalla,
                style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w300),
                maxLines: 1,
              ),
            ),
            Row(children: [
              _boton('C', bg: Colors.grey.shade200, onTap: _limpiar),
              _boton('⌫', bg: Colors.grey.shade200, onTap: _borrarUltimo),
              _boton('÷', bg: const Color(0xFFE8F5E9), fg: _verde, onTap: () => _aplicarOperador('÷')),
              _boton('×', bg: const Color(0xFFE8F5E9), fg: _verde, onTap: () => _aplicarOperador('×')),
            ]),
            Row(children: [
              _boton('7', onTap: () => _presionarNumero('7')),
              _boton('8', onTap: () => _presionarNumero('8')),
              _boton('9', onTap: () => _presionarNumero('9')),
              _boton('−', bg: const Color(0xFFE8F5E9), fg: _verde, onTap: () => _aplicarOperador('−')),
            ]),
            Row(children: [
              _boton('4', onTap: () => _presionarNumero('4')),
              _boton('5', onTap: () => _presionarNumero('5')),
              _boton('6', onTap: () => _presionarNumero('6')),
              _boton('+', bg: const Color(0xFFE8F5E9), fg: _verde, onTap: () => _aplicarOperador('+')),
            ]),
            Row(children: [
              _boton('1', onTap: () => _presionarNumero('1')),
              _boton('2', onTap: () => _presionarNumero('2')),
              _boton('3', onTap: () => _presionarNumero('3')),
              _boton('=', bg: _verde, fg: Colors.white, onTap: _igual),
            ]),
            Row(children: [
              _boton('0', onTap: () => _presionarNumero('0')),
              _boton('.', onTap: _presionarPunto),
              _boton('', bg: Colors.transparent),
              _boton('', bg: Colors.transparent),
            ]),
          ],
        ),
      ),
    );
  }
}
