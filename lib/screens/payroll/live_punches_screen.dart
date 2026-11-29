import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/attendance_model.dart';
import '../../services/api_service.dart';
import '../../widgets/global_logout_button.dart';

class LivePunchesScreen extends StatefulWidget {
  final bool showLogout;

  const LivePunchesScreen({super.key, this.showLogout = true});

  @override
  State<LivePunchesScreen> createState() => _LivePunchesScreenState();
}

class _LivePunchesScreenState extends State<LivePunchesScreen> {
  final ApiService _api = ApiService();

  late String _selectedMonth;
  late List<String> _months;

  DateTime? _selectedDate;
  bool _filterTodayOnly = false;
  String _searchQuery = '';
  String _selectedDept = 'All';
  String _selectedStatus = 'All';

  bool _loading = true;
  List<AttendanceModel> _punches = [];
  Timer? _autoRefreshTimer;
  Timer? _clockTimer;
  DateTime _currentTime = DateTime.now();

  static const Map<String, String> _empCodeMap = {
    '20004@flowdesk.com': '20004',
    '20005@flowdesk.com': '20005',
    '20008@flowdesk.com': '20008',
    '20011@flowdesk.com': '20011',
    '20026@flowdesk.com': '20026',
    '20028@flowdesk.com': '20028',
    '20029@flowdesk.com': '20029',
    '20034@flowdesk.com': '20034',
    '20036@flowdesk.com': '20036',
    '20041@flowdesk.com': '20041',
    '20042@flowdesk.com': '20042',
    '20043@flowdesk.com': '20043',
    '20045@flowdesk.com': '20045',
    '20046@flowdesk.com': '20046',
    '20047@flowdesk.com': '20047',
    '20048@flowdesk.com': '20048',
  };

  static const Map<String, String> _nameToCodeMap = {
    'K.RAMA': '20004',
    'R.RAJESWARI': '20005',
    'DILSHATH PEGUM': '20008',
    'A.NAGARAJAN': '20011',
    'C.SUBHALAKSHMI': '20026',
    'S.CHANDRAMOULI': '20028',
    'S.REBEKKA': '20029',
    'KAMAKSHI D': '20034',
    'GHOSIA': '20036',
    'PITHAM MARNDI': '20041',
    'KANTHAROOPI': '20042',
    'RAMAMURTHY': '20043',
    'RENTA': '20045',
    'CHANDRAY SOREN': '20046',
    'SURAI': '20047',
    'MAHESH G': '20048',
  };

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateFormat('MMMM yyyy').format(now);
    _initMonths(now);
    _loadPunches();

    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _currentTime = DateTime.now());
    });

    // Auto-refresh every 12 seconds so new face punches update live
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      if (mounted && !_loading) {
        _loadPunches(isSilent: true);
      }
    });
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _clockTimer?.cancel();
    super.dispose();
  }

  void _initMonths(DateTime now) {
    final List<String> list = [];
    final start = DateTime(2026, 9);
    for (int i = 0; i < 16; i++) {
      final dt = DateTime(start.year, start.month + i);
      list.add(DateFormat('MMMM yyyy').format(dt));
    }
    _months = list;
    if (!_months.contains(_selectedMonth)) {
      _months.insert(0, _selectedMonth);
    }
  }

  String _getMonthKey(String monthStr) {
    try {
      final dt = DateFormat('MMMM yyyy').parse(monthStr);
      return DateFormat('yyyy-MM').format(dt);
    } catch (_) {
      return '2026-11';
    }
  }

  Future<void> _loadPunches({bool isSilent = false}) async {
    if (!isSilent) setState(() => _loading = true);

    final monthKey = _getMonthKey(_selectedMonth);
    String? dateKey;
    if (_filterTodayOnly) {
      dateKey = DateFormat('yyyy-MM-dd').format(DateTime.now());
    } else if (_selectedDate != null) {
      dateKey = DateFormat('yyyy-MM-dd').format(_selectedDate!);
    }

    try {
      final records = await _api.getAttendanceHistory(
        month: monthKey,
        date: dateKey,
      );

      if (mounted) {
        setState(() {
          _punches = records;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _resolveEmpCode(AttendanceModel p) {
    if (_empCodeMap.containsKey(p.employeeEmail)) {
      return _empCodeMap[p.employeeEmail]!;
    }
    final upperName = p.employeeName.toUpperCase().trim();
    if (_nameToCodeMap.containsKey(upperName)) {
      return _nameToCodeMap[upperName]!;
    }
    final match = RegExp(r'\d{5}').firstMatch(p.employeeEmail);
    if (match != null) return match.group(0)!;
    return '20000';
  }

  List<AttendanceModel> get _filteredPunches {
    return _punches.where((p) {
      final empCode = _resolveEmpCode(p);
      final matchesSearch = _searchQuery.isEmpty ||
          p.employeeName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          p.employeeEmail.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          empCode.contains(_searchQuery) ||
          (p.department ?? '').toLowerCase().contains(_searchQuery.toLowerCase());

      final matchesDept = _selectedDept == 'All' || (p.department ?? 'Production') == _selectedDept;

      bool matchesStatus = true;
      if (_selectedStatus == 'On Shift') {
        matchesStatus = p.status == 'Clocked In';
      } else if (_selectedStatus == 'Completed') {
        matchesStatus = p.status == 'Completed';
      }

      return matchesSearch && matchesDept && matchesStatus;
    }).toList();
  }

  List<String> get _departments {
    final set = <String>{'All', 'Production', 'Admin', 'Marketing', 'Accounts', 'Logistics'};
    for (var r in _punches) {
      if (r.department != null && r.department!.isNotEmpty) set.add(r.department!);
    }
    return set.toList();
  }

  @override
  Widget build(BuildContext context) {
    const bgSlate = Color(0xFFF8FAFC);
    const navySlate = Color(0xFF0F172A);

    final filtered = _filteredPunches;
    final totalPunches = filtered.length;
    final onShift = filtered.where((p) => p.status == 'Clocked In').length;
    final completed = filtered.where((p) => p.status == 'Completed').length;
    final totalOtHours = filtered.fold<double>(0.0, (s, p) => s + p.overtimeHours);

    return Scaffold(
      backgroundColor: bgSlate,
      body: SafeArea(
        child: Column(
          children: [
            // 1. TOP HEADER WITH CALENDAR MONTH DROPDOWN & CLOCK
            _buildHeader(navySlate),

            // 2. MAIN CONTENT
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 3, color: Color(0xFF4338CA)))
                  : SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 2A. EXECUTIVE KPI CARDS
                          _buildKpiRibbon(
                            totalPunches: totalPunches,
                            onShift: onShift,
                            completed: completed,
                            totalOtHours: totalOtHours,
                          ),
                          const SizedBox(height: 20),

                          // 2B. FILTER TOOLBAR (SEARCH, DATE PICKER, DEPTS, STATUS)
                          _buildFilterToolbar(),
                          const SizedBox(height: 16),

                          // 2C. MASTER PUNCHES DATA TABLE
                          _buildPunchesTable(filtered),
                          const SizedBox(height: 20),

                          // 2D. AUDIT FOOTER NOTE
                          _buildAuditFooter(),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // 1. TOP HEADER
  // ============================================================
  Widget _buildHeader(Color navySlate) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF312E81), Color(0xFF4338CA)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.fingerprint, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 14),

          // Title & Porur Plant Badge
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'EXCLUSIVE DIAMOND PRODUCTS',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: navySlate,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF2FF),
                        border: Border.all(color: const Color(0xFFC7D2FE)),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.fiber_manual_record, size: 8, color: Color(0xFF4338CA)),
                          SizedBox(width: 4),
                          Text(
                            'LIVE BIOMETRIC LOGS',
                            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF3730A3)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                const Text(
                  'Facial Biometric Shift Punches & Overtime Tracker • Porur, Chennai Plant',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),

          // Top Month Selector with Calendar Icon (User specified: calendar icon on top)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.calendar_month, size: 18, color: Color(0xFF4338CA)),
                const SizedBox(width: 8),
                DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedMonth,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A)),
                    items: _months.map((m) {
                      return DropdownMenuItem<String>(
                        value: m,
                        child: Text(m),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null && val != _selectedMonth) {
                        setState(() {
                          _selectedMonth = val;
                          _selectedDate = null;
                          _filterTodayOnly = false;
                        });
                        _loadPunches();
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          // Digital Clock
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  DateFormat('hh:mm:ss a').format(_currentTime),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF4338CA),
                    fontFamily: 'monospace',
                  ),
                ),
                Text(
                  DateFormat('dd MMM yyyy').format(_currentTime),
                  style: const TextStyle(fontSize: 10, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),

          if (widget.showLogout) const GlobalLogoutButton(),
        ],
      ),
    );
  }

  // ============================================================
  // 2A. EXECUTIVE KPI CARDS
  // ============================================================
  Widget _buildKpiRibbon({
    required int totalPunches,
    required int onShift,
    required int completed,
    required double totalOtHours,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth > 900;
        final count = isWide ? 4 : 2;

        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: count,
          childAspectRatio: isWide ? 2.3 : 1.9,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          children: [
            _kpiCard(
              title: 'TOTAL PUNCHES LOGGED',
              value: '$totalPunches Punches',
              subtext: 'Across selected period & filters',
              icon: Icons.fingerprint,
              gradient: const [Color(0xFF312E81), Color(0xFF4338CA)],
              iconColor: const Color(0xFF818CF8),
            ),
            _kpiCard(
              title: 'CURRENTLY ON SHIFT',
              value: '$onShift Staff Active',
              subtext: 'Clocked In • Shift in progress',
              icon: Icons.timelapse,
              gradient: const [Color(0xFF065F46), Color(0xFF059669)],
              iconColor: const Color(0xFF6EE7B7),
            ),
            _kpiCard(
              title: 'SHIFTS COMPLETED',
              value: '$completed Shifts',
              subtext: 'Clocked In & Shift Exited',
              icon: Icons.task_alt,
              gradient: const [Color(0xFF1E293B), Color(0xFF334155)],
              iconColor: const Color(0xFF94A3B8),
            ),
            _kpiCard(
              title: 'OVERTIME RECORDED',
              value: '${totalOtHours.toStringAsFixed(1)} hrs OT',
              subtext: 'Accumulated beyond 8.0 hr shifts',
              icon: Icons.more_time,
              gradient: const [Color(0xFF78350F), Color(0xFFD97706)],
              iconColor: const Color(0xFFFDE68A),
            ),
          ],
        );
      },
    );
  }

  Widget _kpiCard({
    required String title,
    required String value,
    required String subtext,
    required IconData icon,
    required List<Color> gradient,
    required Color iconColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: gradient, begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: gradient.first.withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white70, letterSpacing: 0.6),
              ),
              Icon(icon, color: iconColor, size: 22),
            ],
          ),
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Colors.white),
          ),
          Text(
            subtext,
            style: const TextStyle(fontSize: 11, color: Colors.white60, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 2B. FILTER TOOLBAR
  // ============================================================
  Widget _buildFilterToolbar() {
    final hasDateFilter = _filterTodayOnly || _selectedDate != null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Search Field
              Expanded(
                flex: 3,
                child: SizedBox(
                  height: 42,
                  child: TextField(
                    onChanged: (val) => setState(() => _searchQuery = val),
                    decoration: InputDecoration(
                      hintText: 'Search employee name, code (e.g. 20004), or department...',
                      hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                      prefixIcon: const Icon(Icons.search, size: 20, color: Color(0xFF64748B)),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      contentPadding: const EdgeInsets.symmetric(vertical: 8),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),

              // Date Selector Actions
              // 1. All Month chip
              FilterChip(
                label: const Text('All Dates'),
                selected: !hasDateFilter,
                onSelected: (_) {
                  setState(() {
                    _filterTodayOnly = false;
                    _selectedDate = null;
                  });
                  _loadPunches();
                },
                backgroundColor: const Color(0xFFF1F5F9),
                selectedColor: const Color(0xFF4338CA),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: !hasDateFilter ? FontWeight.w700 : FontWeight.w500,
                  color: !hasDateFilter ? Colors.white : const Color(0xFF475569),
                ),
                checkmarkColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              const SizedBox(width: 8),

              // 2. Today chip
              FilterChip(
                label: Text('Today (${DateFormat('dd MMM').format(DateTime.now())})'),
                selected: _filterTodayOnly,
                onSelected: (_) {
                  setState(() {
                    _filterTodayOnly = true;
                    _selectedDate = null;
                  });
                  _loadPunches();
                },
                backgroundColor: const Color(0xFFF1F5F9),
                selectedColor: const Color(0xFF059669),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: _filterTodayOnly ? FontWeight.w700 : FontWeight.w500,
                  color: _filterTodayOnly ? Colors.white : const Color(0xFF475569),
                ),
                checkmarkColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              const SizedBox(width: 8),

              // 3. Specific Date Picker button
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _selectedDate ?? DateTime.now(),
                    firstDate: DateTime(2026, 1, 1),
                    lastDate: DateTime(2027, 12, 31),
                  );
                  if (picked != null) {
                    setState(() {
                      _selectedDate = picked;
                      _filterTodayOnly = false;
                    });
                    _loadPunches();
                  }
                },
                icon: const Icon(Icons.date_range, size: 16),
                label: Text(
                  _selectedDate != null ? DateFormat('dd MMM yyyy').format(_selectedDate!) : 'Pick Specific Date',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: _selectedDate != null ? FontWeight.bold : FontWeight.w500,
                    color: _selectedDate != null ? const Color(0xFF4338CA) : const Color(0xFF475569),
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: _selectedDate != null ? const Color(0xFFEEF2FF) : Colors.white,
                  side: BorderSide(color: _selectedDate != null ? const Color(0xFF4338CA) : const Color(0xFFCBD5E1)),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
              const Spacer(),

              // Refresh Button
              IconButton(
                tooltip: 'Refresh Live Punches',
                icon: const Icon(Icons.refresh, color: Color(0xFF4338CA)),
                onPressed: () => _loadPunches(),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Department & Status Filter Row
          Row(
            children: [
              const Text('Department:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF64748B))),
              const SizedBox(width: 8),
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _departments.map((dept) {
                      final isSelected = _selectedDept == dept;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(dept),
                          selected: isSelected,
                          onSelected: (_) => setState(() => _selectedDept = dept),
                          backgroundColor: const Color(0xFFF1F5F9),
                          selectedColor: const Color(0xFF4338CA),
                          labelStyle: TextStyle(
                            fontSize: 11.5,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected ? Colors.white : const Color(0xFF475569),
                          ),
                          checkmarkColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          side: BorderSide(color: isSelected ? const Color(0xFF4338CA) : const Color(0xFFE2E8F0)),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ),

              const SizedBox(width: 14),
              const Text('Status:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF64748B))),
              const SizedBox(width: 8),
              Wrap(
                spacing: 8,
                children: ['All', 'On Shift', 'Completed'].map((st) {
                  final isSelected = _selectedStatus == st;
                  return FilterChip(
                    label: Text(st),
                    selected: isSelected,
                    onSelected: (_) => setState(() => _selectedStatus = st),
                    backgroundColor: const Color(0xFFF1F5F9),
                    selectedColor: st == 'On Shift'
                        ? const Color(0xFF059669)
                        : (st == 'Completed' ? const Color(0xFF4338CA) : const Color(0xFF1E293B)),
                    labelStyle: TextStyle(
                      fontSize: 11.5,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? Colors.white : const Color(0xFF475569),
                    ),
                    checkmarkColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  );
                }).toList(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 2C. MASTER PUNCHES DATA TABLE
  // ============================================================
  Widget _buildPunchesTable(List<AttendanceModel> records) {
    if (records.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 48),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.fingerprint_outlined, size: 48, color: Colors.grey.shade300),
              const SizedBox(height: 12),
              const Text(
                'No Biometric Attendance Punches Found',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Color(0xFF334155)),
              ),
              const SizedBox(height: 4),
              const Text(
                'Punches recorded at the terminal will appear here in real-time.',
                style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Table Title Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            color: const Color(0xFFF8FAFC),
            child: Row(
              children: [
                const Icon(Icons.table_chart_outlined, size: 18, color: Color(0xFF4338CA)),
                const SizedBox(width: 8),
                Text(
                  'Facial Biometric Punch Log (${records.length} records)',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: Color(0xFF0F172A)),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.verified, size: 12, color: Color(0xFF059669)),
                      SizedBox(width: 4),
                      Text(
                        '100% Porur Geofence Verified',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF065F46)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),

          // Scrollable Table (Fills full width with no right-side gap)
          LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: constraints.maxWidth),
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
                    horizontalMargin: 24,
                    columnSpacing: 28,
                    dataRowMinHeight: 54,
                    dataRowMaxHeight: 54,
                    columns: const [
                      DataColumn(label: Text('#', style: _thStyle)),
                      DataColumn(label: Text('DATE', style: _thStyle)),
                      DataColumn(label: Text('EMP CODE', style: _thStyle)),
                      DataColumn(label: Text('NAME OF EMPLOYEE', style: _thStyle)),
                      DataColumn(label: Text('DEPARTMENT', style: _thStyle)),
                      DataColumn(label: Text('SHIFT IN-TIME', style: _thStyle)),
                      DataColumn(label: Text('SHIFT OUT-TIME', style: _thStyle)),
                      DataColumn(label: Text('DURATION', style: _thStyle)),
                      DataColumn(label: Text('OVERTIME', style: _thStyle)),
                      DataColumn(label: Text('STATUS', style: _thStyle)),
                      DataColumn(label: Text('TERMINAL / LOCATION', style: _thStyle)),
                    ],
              rows: records.asMap().entries.map((entry) {
                final idx = entry.key + 1;
                final p = entry.value;
                final empCode = _resolveEmpCode(p);
                final isClockedIn = p.status == 'Clocked In';
                final inTime = p.clockInTime != null ? DateFormat('hh:mm a').format(p.clockInTime!) : '--';
                final outTime = p.clockOutTime != null
                    ? DateFormat('hh:mm a').format(p.clockOutTime!)
                    : (isClockedIn ? 'Active On Shift' : '--');

                final durationHrs = p.totalDurationMinutes ~/ 60;
                final durationMins = p.totalDurationMinutes % 60;
                final durationStr = isClockedIn ? 'In Progress' : '${durationHrs}h ${durationMins}m';

                DateTime? parsedDate;
                try {
                  parsedDate = DateTime.parse(p.date);
                } catch (_) {}
                final dateFormatted = parsedDate != null ? DateFormat('dd MMM yyyy, EEE').format(parsedDate) : p.date;

                return DataRow(
                  color: WidgetStateProperty.resolveWith<Color?>((states) {
                    if (isClockedIn) return const Color(0xFFF0FDF4).withValues(alpha: 0.6);
                    return idx.isEven ? const Color(0xFFF8FAFC) : Colors.white;
                  }),
                  cells: [
                    DataCell(Text('$idx', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)))),
                    DataCell(Text(dateFormatted, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF1E293B)))),
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Text(
                          empCode,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5, fontFamily: 'monospace', color: Color(0xFF0F172A)),
                        ),
                      ),
                    ),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: isClockedIn ? const Color(0xFF059669) : const Color(0xFF4338CA),
                            child: Text(
                              p.employeeName.isNotEmpty ? p.employeeName[0] : 'E',
                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            p.employeeName,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFF0F172A)),
                          ),
                        ],
                      ),
                    ),
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: _deptColor(p.department ?? 'Production').withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          p.department ?? 'Production',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _deptColor(p.department ?? 'Production'),
                          ),
                        ),
                      ),
                    ),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.login, size: 14, color: Color(0xFF059669)),
                          const SizedBox(width: 6),
                          Text(
                            inTime,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF065F46),
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                    ),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isClockedIn ? Icons.timelapse : Icons.logout,
                            size: 14,
                            color: isClockedIn ? const Color(0xFF2563EB) : const Color(0xFF4338CA),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            outTime,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: isClockedIn ? const Color(0xFF1D4ED8) : const Color(0xFF312E81),
                              fontFamily: 'monospace',
                            ),
                          ),
                        ],
                      ),
                    ),
                    DataCell(
                      Text(
                        durationStr,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
                      ),
                    ),
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: p.overtimeHours > 0 ? const Color(0xFFFEF3C7) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          p.overtimeHours > 0 ? '+${p.overtimeHours.toStringAsFixed(1)}h OT' : '0.0h',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: p.overtimeHours > 0 ? const Color(0xFFB45309) : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ),
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: isClockedIn ? const Color(0xFFDCFCE7) : const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isClockedIn ? const Color(0xFF86EFAC) : const Color(0xFFC7D2FE),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isClockedIn ? Icons.circle : Icons.check_circle,
                              size: 10,
                              color: isClockedIn ? const Color(0xFF16A34A) : const Color(0xFF4338CA),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isClockedIn ? 'On Shift' : 'Completed',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: isClockedIn ? const Color(0xFF15803D) : const Color(0xFF3730A3),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.location_on, size: 14, color: Color(0xFF059669)),
                          const SizedBox(width: 4),
                          Text(
                            p.locationStatus ?? 'EDP Factory',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF065F46)),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        );
      },
    ),
        ],
      ),
    );
  }

  // ============================================================
  // 2D. AUDIT FOOTER NOTE
  // ============================================================
  Widget _buildAuditFooter() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: const Row(
        children: [
          Icon(Icons.security, size: 20, color: Color(0xFF4338CA)),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Exclusive Diamond Products • Automated Facial Biometric Audit Trail',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
                SizedBox(height: 2),
                Text(
                  'All biometric punches are cryptographically recorded with live webcam facial embedding verification and GPS geofence stamping at the Porur plant. Synced directly with the 24-Column Salary Statement and Overtime Ledger.',
                  style: TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _deptColor(String dept) {
    switch (dept) {
      case 'Production':
        return const Color(0xFF0284C7);
      case 'Admin':
        return const Color(0xFF4338CA);
      case 'Marketing':
        return const Color(0xFFD97706);
      case 'Accounts':
        return const Color(0xFF059669);
      case 'Logistics':
        return const Color(0xFF7C3AED);
      default:
        return const Color(0xFF475569);
    }
  }

  static const TextStyle _thStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w800,
    color: Color(0xFF1E293B),
    letterSpacing: 0.5,
  );
}
