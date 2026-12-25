import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../main.dart';
import '../data/chart_storage.dart';
import '../data/city_search.dart';
import '../models/saved_chart.dart';

class ChartFormScreen extends StatefulWidget {
  final VoidCallback onSaved;
  const ChartFormScreen({super.key, required this.onSaved});

  @override
  State<ChartFormScreen> createState() => _ChartFormScreenState();
}

class _ChartFormScreenState extends State<ChartFormScreen> {
  final _name = TextEditingController();
  final _place = TextEditingController(text: 'Москва');
  final _lat = TextEditingController(text: '55.75');
  final _lon = TextEditingController(text: '37.62');
  final _cityQuery = TextEditingController();
  String _kind = 'natal';
  DateTime _date = DateTime(1990, 5, 15);
  TimeOfDay _time = const TimeOfDay(hour: 11, minute: 30);
  double _tz = 3;
  bool _dst = false; // add one hour (summer time) on top of the zone
  String? _error;
  List<City> _offline = const [];
  List<City> _matches = const [];
  bool _showMatches = false;

  @override
  void initState() {
    super.initState();
    CitySearch.loadOffline().then((list) {
      if (mounted) setState(() => _offline = list);
    });
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(
        context: context,
        initialDate: _date,
        firstDate: DateTime(1900),
        lastDate: DateTime(2100));
    if (d != null) setState(() => _date = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(context: context, initialTime: _time);
    if (t != null) setState(() => _time = t);
  }

  void _onQueryChanged(String q) {
    setState(() {
      _showMatches = q.isNotEmpty;
      _matches = CitySearch.searchOffline(_offline, q);
    });
  }

  void _pickCity(City c) {
    setState(() {
      _place.text = c.name;
      _lat.text = c.lat.toStringAsFixed(2);
      _lon.text = c.lon.toStringAsFixed(2);
      _tz = c.tz;
      _showMatches = false;
      _cityQuery.clear();
    });
  }

  Future<void> _onlineSearch() async {
    final q = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
              backgroundColor: kCard,
              title: const Text('Поиск города онлайн'),
              content: TextField(
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Название города'),
                onSubmitted: (v) => Navigator.pop(context, v),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Отмена')),
              ],
            ));
    if (q == null || q.trim().isEmpty) return;
    final results = await CitySearch.searchOnline(q.trim());
    if (!mounted) return;
    if (results.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Ничего не найдено или нет сети')));
      return;
    }
    final picked = await showModalBottomSheet<City>(
        context: context,
        backgroundColor: kCard,
        builder: (context) => SafeArea(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final c in results)
                    ListTile(
                      title: Text(c.name, style: const TextStyle(color: kText)),
                      subtitle: Text(
                          '${c.lat.toStringAsFixed(2)}, ${c.lon.toStringAsFixed(2)}'
                          '  ·  UTC${c.tz >= 0 ? '+' : ''}${c.tz}',
                          style: const TextStyle(color: kMuted)),
                      onTap: () => Navigator.pop(context, c),
                    ),
                ],
              ),
            ));
    if (picked != null) _pickCity(picked);
  }

  void _save() {
    final lat = double.tryParse(_lat.text.replaceAll(',', '.'));
    final lon = double.tryParse(_lon.text.replaceAll(',', '.'));
    if (lat == null || lat.abs() > 90 || lon == null || lon.abs() > 180) {
      setState(() => _error = 'Проверьте широту/долготу');
      return;
    }
    final name = _name.text.trim().isEmpty ? 'Карта' : _name.text.trim();
    final chart = SavedChart(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: name,
      year: _date.year,
      month: _date.month,
      day: _date.day,
      hour: _time.hour,
      minute: _time.minute,
      tzOffsetHours: _tz + (_dst ? 1 : 0),
      lat: lat,
      lon: lon,
      placeName: _place.text.trim().isEmpty ? '—' : _place.text.trim(),
      kind: _kind,
    );
    ChartStorage.save(chart).then((_) => widget.onSaved());
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Новая карта')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Имя карты')),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Натив', style: TextStyle(color: kText)),
                selected: _kind == 'natal',
                visualDensity: VisualDensity.compact,
                backgroundColor: kCard,
                selectedColor: kAccent.withValues(alpha: 0.25),
                side: const BorderSide(color: kMuted),
                onSelected: (_) => setState(() => _kind = 'natal'),
              ),
              ChoiceChip(
                label: const Text('Событие', style: TextStyle(color: kText)),
                selected: _kind == 'event',
                visualDensity: VisualDensity.compact,
                backgroundColor: kCard,
                selectedColor: kAccent.withValues(alpha: 0.25),
                side: const BorderSide(color: kMuted),
                onSelected: (_) => setState(() => _kind = 'event'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // --- City picker: offline list + online search ---
          Row(children: [
            Expanded(
              child: TextField(
                controller: _cityQuery,
                decoration: const InputDecoration(
                    labelText: 'Город (из списка)',
                    hintText: 'Начните вводить название',
                    suffixIcon: Icon(Icons.location_city, color: kAccent)),
                onChanged: _onQueryChanged,
                onTap: () => setState(() => _showMatches = true),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                  foregroundColor: kAccent, side: const BorderSide(color: kAccent)),
              onPressed: _onlineSearch,
              icon: const Icon(Icons.wifi_tethering, size: 18),
              label: const Text('Онлайн'),
            ),
          ]),
          if (_showMatches && _matches.isNotEmpty)
            Container(
              constraints: const BoxConstraints(maxHeight: 220),
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                  color: kCard, borderRadius: BorderRadius.circular(8)),
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (final c in _matches)
                    ListTile(
                      dense: true,
                      title:
                          Text(c.name, style: const TextStyle(color: kText)),
                      subtitle: Text(
                          '${c.lat.toStringAsFixed(2)}, ${c.lon.toStringAsFixed(2)}'
                          '  ·  UTC${c.tz >= 0 ? '+' : ''}${c.tz}',
                          style: const TextStyle(color: kMuted, fontSize: 12)),
                      onTap: () => _pickCity(c),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(DateFormat('dd.MM.yyyy').format(_date)),
            trailing: const Icon(Icons.event, color: kAccent),
            onTap: _pickDate,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_time.format(context),
                style: const TextStyle(fontSize: 18)),
            subtitle: const Text('время рождения, 24-часовой формат'),
            trailing: const Icon(Icons.schedule, color: kAccent),
            onTap: _pickTime,
          ),
          DropdownButtonFormField<double>(
            key: ValueKey(_tz),
            initialValue: _tz,
            decoration: const InputDecoration(labelText: 'Часовой пояс'),
            items: [
              for (var h = -12.0; h <= 14.0; h += 0.5)
                DropdownMenuItem(
                    value: h,
                    child: Text('UTC${h >= 0 ? '+' : ''}$h')),
            ],
            onChanged: (v) => setState(() => _tz = v ?? _tz),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _dst,
            activeColor: kAccent,
            title: const Text('Летнее время (DST)',
                style: TextStyle(fontSize: 15)),
            subtitle: const Text(
                'плюс один час к поясу (Нальчик, июнь 1992 — UTC+4)',
                style: TextStyle(fontSize: 12, color: kMuted)),
            onChanged: (v) => setState(() => _dst = v),
          ),
          const SizedBox(height: 12),
          TextField(
              controller: _place,
              decoration: const InputDecoration(labelText: 'Место (название)')),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
                child: TextField(
                    controller: _lat,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true, signed: true),
                    decoration:
                        const InputDecoration(labelText: 'Широта, °'))),
            const SizedBox(width: 12),
            Expanded(
                child: TextField(
                    controller: _lon,
                    keyboardType: const TextInputType.numberWithOptions(
                        decimal: true, signed: true),
                    decoration:
                        const InputDecoration(labelText: 'Долгота, °'))),
          ]),
          if (_error != null)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!,
                    style: const TextStyle(color: Colors.redAccent))),
          const SizedBox(height: 20),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: kAccent, foregroundColor: kBg),
            onPressed: _save,
            child: const Text('Сохранить карту'),
          ),
        ],
      ),
    );
  }
}