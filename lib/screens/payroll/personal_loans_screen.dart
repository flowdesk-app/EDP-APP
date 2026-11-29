import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../models/payroll_model.dart';
import '../../services/api_service.dart';
import '../../services/payroll_pdf_service.dart';
import '../../widgets/global_logout_button.dart';

class PersonalLoansScreen extends StatefulWidget {
  final bool showLogout;

  const PersonalLoansScreen({super.key, this.showLogout = true});

  @override
  State<PersonalLoansScreen> createState() => _PersonalLoansScreenState();
}

class _PersonalLoansScreenState extends State<PersonalLoansScreen> {
  final ApiService _api = ApiService();
  final NumberFormat _intFmt = NumberFormat('#,##,##0', 'en_IN');

  late String _selectedMonth;
  late List<String> _months;

  bool _loading = true;
  List<PersonalLoanRecord> _loanRecords = [];
  String _searchQuery = '';
  String _selectedDept = 'All';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    // Default to current calendar month (e.g. "November 2026").
    // When calendar turns to December 2026, it will automatically switch to "December 2026".
    _selectedMonth = DateFormat('MMMM yyyy').format(now);
    _initMonths(now);
    _loadData();
  }

  void _initMonths(DateTime now) {
    final List<String> list = [];
    final start = DateTime(2026, 9); // Base month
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

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final monthKey = _getMonthKey(_selectedMonth);

    try {
      final loans = await _api.getPersonalLoans(month: monthKey);
      if (mounted) {
        setState(() {
          _loanRecords = loans;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<PersonalLoanRecord> get _filteredRecords {
    return _loanRecords.where((l) {
      final matchesSearch = _searchQuery.isEmpty ||
          l.employeeName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          l.empNo.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          l.department.toLowerCase().contains(_searchQuery.toLowerCase());
      final matchesDept = _selectedDept == 'All' || l.department == _selectedDept;
      return matchesSearch && matchesDept;
    }).toList();
  }

  List<String> get _departments {
    final set = <String>{'All'};
    for (var r in _loanRecords) {
      if (r.department.isNotEmpty) set.add(r.department);
    }
    return set.toList();
  }

  @override
  Widget build(BuildContext context) {
    const bgSlate = Color(0xFFF8FAFC);
    const navySlate = Color(0xFF0F172A);

    final totalSanctioned = _loanRecords.fold<double>(0.0, (s, l) => s + l.loanSanctioned);
    final totalPrevious = _loanRecords.fold<double>(0.0, (s, l) => s + l.previousBalance);
    final totalDeduction = _loanRecords.fold<double>(0.0, (s, l) => s + l.monthlyDeduction);
    final totalClosing = _loanRecords.fold<double>(0.0, (s, l) => s + l.closingBalance);

    final totalsMap = {
      'loanSanctioned': totalSanctioned,
      'previousBalance': totalPrevious,
      'monthlyDeduction': totalDeduction,
      'closingBalance': totalClosing,
    };

    return Scaffold(
      backgroundColor: bgSlate,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(navySlate),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator(strokeWidth: 3, color: Color(0xFF4338CA)))
                  : SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. TOP EXECUTIVE KPI CARDS (Big, spacious, fills the upper area)
                          _buildExecutiveKpiCards(
                            totalSanctioned: totalSanctioned,
                            totalPrevious: totalPrevious,
                            totalDeduction: totalDeduction,
                            totalClosing: totalClosing,
                          ),
                          const SizedBox(height: 20),

                          // 2. SEARCH, DEPARTMENT FILTER & PDF EXPORT TOOLBAR
                          _buildFilterToolbar(totalsMap),
                          const SizedBox(height: 16),

                          // 3. FULL-WIDTH SPACIOUS MASTER LOAN TABLE
                          _buildSpaciousMasterTable(
                            totalSanctioned: totalSanctioned,
                            totalPrevious: totalPrevious,
                            totalDeduction: totalDeduction,
                            totalClosing: totalClosing,
                          ),
                          const SizedBox(height: 20),

                          // 4. POLICY & STATUTORY AUDIT FOOTER NOTE
                          _buildAuditFooterCard(),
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
  // 1. TOP EXECUTIVE KPI CARDS
  // ============================================================
  Widget _buildExecutiveKpiCards({
    required double totalSanctioned,
    required double totalPrevious,
    required double totalDeduction,
    required double totalClosing,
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
              title: 'TOTAL LOANS SANCTIONED',
              value: '₹ ${_intFmt.format(totalSanctioned)}',
              subtext: '${_loanRecords.length} Active Staff Accounts approved',
              icon: Icons.account_balance_wallet,
              gradient: const [Color(0xFF312E81), Color(0xFF4338CA)],
              iconColor: const Color(0xFF818CF8),
            ),
            _kpiCard(
              title: 'STARTING BALANCE (${_selectedMonth.split(' ').first.toUpperCase()})',
              value: '₹ ${_intFmt.format(totalPrevious)}',
              subtext: 'Carryover from previous month ledger',
              icon: Icons.history,
              gradient: const [Color(0xFF1E293B), Color(0xFF334155)],
              iconColor: const Color(0xFF94A3B8),
            ),
            _kpiCard(
              title: 'MONTHLY RECOVERIES',
              value: '₹ ${_intFmt.format(totalDeduction)}',
              subtext: 'Deducted directly from monthly salary',
              icon: Icons.receipt_long,
              gradient: const [Color(0xFF78350F), Color(0xFFD97706)],
              iconColor: const Color(0xFFFDE68A),
            ),
            _kpiCard(
              title: 'CURRENT OUTSTANDING',
              value: '₹ ${_intFmt.format(totalClosing)}',
              subtext: 'Closing balance remaining to recover',
              icon: Icons.monetization_on,
              gradient: const [Color(0xFF581C87), Color(0xFF7C3AED)],
              iconColor: const Color(0xFFDDD6FE),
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
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: Colors.white, fontFamily: 'monospace'),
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
  // 2. TOOLBAR: SEARCH, DEPARTMENT & ACTIONS
  // ============================================================
  Widget _buildFilterToolbar(Map<String, dynamic> totalsMap) {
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
      child: Row(
        children: [
          // Live search box
          Expanded(
            flex: 3,
            child: SizedBox(
              height: 42,
              child: TextField(
                onChanged: (val) => setState(() => _searchQuery = val),
                decoration: InputDecoration(
                  hintText: 'Search staff name, code (e.g. 20004), or department...',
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

          // Department selector chips
          SingleChildScrollView(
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
                      fontSize: 12,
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
          const Spacer(),

          // + Add Staff Loan Button
          ElevatedButton.icon(
            onPressed: _showAddLoanDialog,
            icon: const Icon(Icons.add_circle_outline, size: 16),
            label: const Text('+ Add Staff Loan'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF4338CA),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 10),

          // Close / Settle Loan Button
          ElevatedButton.icon(
            onPressed: () => _showManageLoanDialog(null),
            icon: const Icon(Icons.published_with_changes, size: 16),
            label: const Text('Close / Settle Loan'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F766E),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 10),

          // Print Document 5 Button
          ElevatedButton.icon(
            onPressed: () {
              PayrollPdfService.printLoanStatementPdf(_loanRecords, totalsMap, _selectedMonth);
            },
            icon: const Icon(Icons.print, size: 16),
            label: const Text('Print Document 5'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0F172A),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // 3. FULL-WIDTH SPACIOUS MASTER TABLE
  // ============================================================
  Widget _buildSpaciousMasterTable({
    required double totalSanctioned,
    required double totalPrevious,
    required double totalDeduction,
    required double totalClosing,
  }) {
    final records = _filteredRecords;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Table header bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Row(
              children: [
                const Icon(Icons.account_balance_wallet, color: Color(0xFF7C3AED), size: 24),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Staff Personal Loan Statement (Document 5)',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Showing ${records.length} of ${_loanRecords.length} staff records as on ${_selectedMonth.toUpperCase()}',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECFDF5),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFA7F3D0)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle, size: 14, color: Color(0xFF059669)),
                      const SizedBox(width: 6),
                      Text(
                        '100% On-Schedule Recoveries (${_selectedMonth.split(' ').first})',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF065F46)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Horizontal scrollable table container that fills entire width
          LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: constraints.maxWidth),
                  child: DataTable(
                    columnSpacing: 28,
                    horizontalMargin: 24,
                    headingRowHeight: 52,
                    dataRowMinHeight: 64,
                    dataRowMaxHeight: 72,
                    headingRowColor: WidgetStateProperty.all(const Color(0xFFF1F5F9)),
                    columns: const [
                      DataColumn(label: Text('#', style: _thStyle)),
                      DataColumn(label: Text('EMP CODE', style: _thStyle)),
                      DataColumn(label: Text('NAME OF EMPLOYEE', style: _thStyle)),
                      DataColumn(label: Text('DEPARTMENT', style: _thStyle)),
                      DataColumn(label: Text('LOAN SANCTIONED', style: _thStyle), numeric: true),
                      DataColumn(label: Text('PREVIOUS BALANCE', style: _thStyle), numeric: true),
                      DataColumn(label: Text('MONTHLY DEDUCTION', style: _thStyle), numeric: true),
                      DataColumn(label: Text('CLOSING BALANCE', style: _thStyle), numeric: true),
                      DataColumn(label: Text('REPAID %', style: _thStyle)),
                      DataColumn(label: Text('STATUS', style: _thStyle)),
                      DataColumn(label: Text('ACTION', style: _thStyle)),
                    ],
                    rows: [
                      ...records.asMap().entries.map((entry) {
                        final idx = entry.key + 1;
                        final l = entry.value;
                        final repaidAmt = l.loanSanctioned - l.closingBalance;
                        final progress = l.loanSanctioned > 0 ? (repaidAmt / l.loanSanctioned).clamp(0.0, 1.0) : 0.0;
                        final isCleared = l.closingBalance <= 0;

                        return DataRow(
                          color: WidgetStateProperty.resolveWith<Color?>((states) {
                            if (states.contains(WidgetState.hovered)) return const Color(0xFFF8FAFC);
                            return idx % 2 == 0 ? const Color(0xFFFAFAFA) : Colors.white;
                          }),
                          cells: [
                            DataCell(Text('$idx', style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8), fontWeight: FontWeight.bold))),
                            DataCell(
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFFCBD5E1)),
                                ),
                                child: Text(
                                  l.empNo,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Color(0xFF0F172A), fontFamily: 'monospace'),
                                ),
                              ),
                            ),
                            DataCell(
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 16,
                                    backgroundColor: const Color(0xFFEDE9FE),
                                    child: Text(
                                      l.employeeName.isNotEmpty ? l.employeeName[0] : 'S',
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Color(0xFF6D28D9)),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    l.employeeName,
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: Color(0xFF0F172A)),
                                  ),
                                ],
                              ),
                            ),
                            DataCell(
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _deptColor(l.department).withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: _deptColor(l.department).withValues(alpha: 0.3)),
                                ),
                                child: Text(
                                  l.department,
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _deptColor(l.department)),
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                '₹ ${_intFmt.format(l.loanSanctioned)}',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1E293B), fontFamily: 'monospace'),
                              ),
                            ),
                            DataCell(
                              Text(
                                '₹ ${_intFmt.format(l.previousBalance)}',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF475569), fontFamily: 'monospace'),
                              ),
                            ),
                            DataCell(
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: const Color(0xFFFDE68A)),
                                ),
                                child: Text(
                                  '₹ ${_intFmt.format(l.monthlyDeduction)}',
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: Color(0xFF92400E), fontFamily: 'monospace'),
                                ),
                              ),
                            ),
                            DataCell(
                              Text(
                                '₹ ${_intFmt.format(l.closingBalance)}',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 13.5,
                                  color: isCleared ? const Color(0xFF059669) : const Color(0xFF6D28D9),
                                  fontFamily: 'monospace',
                                ),
                              ),
                            ),
                            DataCell(
                              Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${(progress * 100).toStringAsFixed(1)}%',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                                  ),
                                  const SizedBox(height: 4),
                                  SizedBox(
                                    width: 80,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(3),
                                      child: LinearProgressIndicator(
                                        value: progress,
                                        minHeight: 6,
                                        backgroundColor: const Color(0xFFE2E8F0),
                                        valueColor: AlwaysStoppedAnimation<Color>(
                                          isCleared ? const Color(0xFF10B981) : const Color(0xFF8B5CF6),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            DataCell(
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isCleared ? const Color(0xFFDCFCE7) : const Color(0xFFECFDF5),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: isCleared ? const Color(0xFF86EFAC) : const Color(0xFFA7F3D0)),
                                ),
                                child: Text(
                                  isCleared ? 'Cleared' : 'Active',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: isCleared ? const Color(0xFF15803D) : const Color(0xFF065F46),
                                  ),
                                ),
                              ),
                            ),
                            DataCell(
                              ElevatedButton.icon(
                                onPressed: () => _showManageLoanDialog(l),
                                icon: const Icon(Icons.edit_note, size: 14),
                                label: Text(
                                  isCleared ? 'Closed' : 'Close / Adjust',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: isCleared ? const Color(0xFF64748B) : const Color(0xFF4338CA),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                  elevation: 0,
                                ),
                              ),
                            ),
                          ],
                        );
                      }),
                      // GRAND TOTALS ROW
                      DataRow(
                        color: WidgetStateProperty.all(const Color(0xFFE2E8F0)),
                        cells: [
                          const DataCell(Text('Σ', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13))),
                          const DataCell(Text('TOTAL', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12))),
                          DataCell(Text('${records.length} Staff Accounts', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13, color: Color(0xFF0F172A)))),
                          const DataCell(Text('All Depts', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Color(0xFF475569)))),
                          DataCell(Text('₹ ${_intFmt.format(totalSanctioned)}', style: _totalCellStyle)),
                          DataCell(Text('₹ ${_intFmt.format(totalPrevious)}', style: _totalCellStyle)),
                          DataCell(
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFDE68A),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '₹ ${_intFmt.format(totalDeduction)}',
                                style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF78350F), fontSize: 13, fontFamily: 'monospace'),
                              ),
                            ),
                          ),
                          DataCell(
                            Text(
                              '₹ ${_intFmt.format(totalClosing)}',
                              style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF581C87), fontSize: 14, fontFamily: 'monospace'),
                            ),
                          ),
                          const DataCell(Text('—', style: TextStyle(color: Color(0xFF94A3B8)))),
                          const DataCell(Text('Verified', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 11, color: Color(0xFF065F46)))),
                          const DataCell(Text('—', style: TextStyle(color: Color(0xFF94A3B8)))),
                        ],
                      ),
                    ],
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
  // 4. AUDIT & RECOVERY POLICY BANNER
  // ============================================================
  Widget _buildAuditFooterCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: const Row(
        children: [
          Icon(Icons.info_outline, color: Color(0xFF4338CA), size: 20),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Statutory Payroll Audit Note: All monthly loan deductions are automatically deducted from the employee gross earnings under Document 1 (Salary Statement) and credited to the closing ledger before the final net disbursement bank transfer advice is issued. Exclusive Diamond Products Staff Welfare Rules, Chennai Plant.',
              style: TextStyle(fontSize: 11.5, color: Color(0xFF475569), height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // TOP EXECUTIVE HEADER BAR
  // ============================================================
  Widget _buildHeader(Color navySlate) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200, width: 1)),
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
            child: const Icon(Icons.account_balance_wallet, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'EXCLUSIVE DIAMOND PRODUCTS',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: navySlate),
                ),
                const SizedBox(height: 1),
                const Text(
                  'Staff Personal Loan Ledger & Recoveries • Porur, Chennai 600116',
                  style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                ),
              ],
            ),
          ),

          // Dynamic Month Selector (defaults to current month, auto-advances)
          Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedMonth,
                icon: const Icon(Icons.keyboard_arrow_down, size: 18, color: Color(0xFF334155)),
                style: const TextStyle(color: Color(0xFF0F172A), fontSize: 13, fontWeight: FontWeight.w700),
                items: _months.map((m) {
                  return DropdownMenuItem<String>(
                    value: m,
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_month, size: 16, color: Color(0xFF4338CA)),
                        const SizedBox(width: 8),
                        Text(m),
                      ],
                    ),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => _selectedMonth = val);
                    _loadData();
                  }
                },
              ),
            ),
          ),
          const SizedBox(width: 12),

          if (widget.showLogout) const GlobalLogoutButton(),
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

  static const List<Map<String, String>> _factoryEmployees = [
    {'empNo': '20004', 'name': 'K.RAMA', 'dept': 'Production'},
    {'empNo': '20005', 'name': 'R.RAJESWARI', 'dept': 'Admin'},
    {'empNo': '20008', 'name': 'DILSHATH PEGUM', 'dept': 'Production'},
    {'empNo': '20011', 'name': 'A.NAGARAJAN', 'dept': 'Marketing'},
    {'empNo': '20026', 'name': 'C.SUBHALAKSHMI', 'dept': 'Accounts'},
    {'empNo': '20028', 'name': 'S.CHANDRAMOULI', 'dept': 'Production'},
    {'empNo': '20029', 'name': 'S.REBEKKA', 'dept': 'Production'},
    {'empNo': '20034', 'name': 'KAMAKSHI D', 'dept': 'Admin'},
    {'empNo': '20036', 'name': 'GHOSIA', 'dept': 'Production'},
    {'empNo': '20041', 'name': 'PITHAM MARNDI', 'dept': 'Production'},
    {'empNo': '20042', 'name': 'KANTHAROOPI', 'dept': 'Production'},
    {'empNo': '20043', 'name': 'RAMAMURTHY', 'dept': 'Logistics'},
    {'empNo': '20045', 'name': 'RENTA', 'dept': 'Production'},
    {'empNo': '20046', 'name': 'CHANDRAY SOREN', 'dept': 'Production'},
    {'empNo': '20047', 'name': 'SURAI', 'dept': 'Production'},
    {'empNo': '20048', 'name': 'MAHESH G', 'dept': 'Admin'},
  ];

  void _showAddLoanDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _AddStaffLoanDialog(
        monthKey: _getMonthKey(_selectedMonth),
        monthDisplay: _selectedMonth,
        existingLoans: _loanRecords,
        factoryEmployees: _factoryEmployees,
        onSuccess: () {
          _loadData();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Staff loan updated successfully! Reflected in Staff Loans and Salary Statement deductions.'),
              backgroundColor: Color(0xFF059669),
            ),
          );
        },
      ),
    );
  }

  void _showManageLoanDialog(PersonalLoanRecord? preselectedLoan) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _ManageStaffLoanDialog(
        monthKey: _getMonthKey(_selectedMonth),
        monthDisplay: _selectedMonth,
        existingLoans: _loanRecords,
        preselectedLoan: preselectedLoan,
        onSuccess: (msg) {
          _loadData();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(msg),
              backgroundColor: const Color(0xFF059669),
            ),
          );
        },
      ),
    );
  }

  static const TextStyle _thStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w800,
    color: Color(0xFF1E293B),
    letterSpacing: 0.5,
  );

  static const TextStyle _totalCellStyle = TextStyle(
    fontWeight: FontWeight.w900,
    fontSize: 13,
    color: Color(0xFF0F172A),
    fontFamily: 'monospace',
  );
}

class _AddStaffLoanDialog extends StatefulWidget {
  final String monthKey;
  final String monthDisplay;
  final List<PersonalLoanRecord> existingLoans;
  final List<Map<String, String>> factoryEmployees;
  final VoidCallback onSuccess;

  const _AddStaffLoanDialog({
    required this.monthKey,
    required this.monthDisplay,
    required this.existingLoans,
    required this.factoryEmployees,
    required this.onSuccess,
  });

  @override
  State<_AddStaffLoanDialog> createState() => _AddStaffLoanDialogState();
}

class _AddStaffLoanDialogState extends State<_AddStaffLoanDialog> {
  final ApiService _api = ApiService();
  final NumberFormat _fmt = NumberFormat('#,##,##0', 'en_IN');

  late String _selectedEmpNo;
  final TextEditingController _sanctionedCtrl = TextEditingController();
  final TextEditingController _deductionCtrl = TextEditingController(text: '1000');
  final TextEditingController _notesCtrl = TextEditingController(text: 'Monthly salary deduction');

  bool _submitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _selectedEmpNo = widget.factoryEmployees.first['empNo']!;
    _sanctionedCtrl.addListener(() => setState(() {}));
    _deductionCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _sanctionedCtrl.dispose();
    _deductionCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Map<String, String> get _currentEmployee {
    return widget.factoryEmployees.firstWhere(
      (e) => e['empNo'] == _selectedEmpNo,
      orElse: () => widget.factoryEmployees.first,
    );
  }

  PersonalLoanRecord? get _existingLoan {
    for (final l in widget.existingLoans) {
      if (l.empNo == _selectedEmpNo) return l;
    }
    return null;
  }

  double get _previousBalance {
    return _existingLoan?.closingBalance ?? _existingLoan?.previousBalance ?? 0.0;
  }

  double get _sanctionedInput {
    return double.tryParse(_sanctionedCtrl.text.replaceAll(',', '').trim()) ?? 0.0;
  }

  double get _deductionInput {
    return double.tryParse(_deductionCtrl.text.replaceAll(',', '').trim()) ?? 0.0;
  }

  double get _totalSanctioned {
    return (_existingLoan?.loanSanctioned ?? 0.0) + _sanctionedInput;
  }

  double get _newPreviousBalance {
    return _previousBalance + _sanctionedInput;
  }

  double get _newClosingBalance {
    return max(0.0, _newPreviousBalance - _deductionInput);
  }

  Future<void> _handleSubmit() async {
    final sanctioned = _sanctionedInput;
    final deduction = _deductionInput;

    if (sanctioned <= 0) {
      setState(() => _errorMessage = 'Please enter a valid loan sanctioned amount greater than 0.');
      return;
    }
    if (deduction <= 0) {
      setState(() => _errorMessage = 'Please enter a monthly deduction amount greater than 0.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      final emp = _currentEmployee;
      final res = await _api.addOrUpdatePersonalLoan(
        empNo: emp['empNo']!,
        employeeName: emp['name']!,
        department: emp['dept']!,
        month: widget.monthKey,
        loanSanctioned: sanctioned,
        monthlyDeduction: deduction,
        notes: _notesCtrl.text.trim(),
      );

      if (mounted) {
        if (res['success'] == true) {
          Navigator.of(context).pop();
          widget.onSuccess();
        } else {
          setState(() {
            _submitting = false;
            _errorMessage = res['error']?.toString() ?? 'Failed to save staff loan.';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorMessage = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final emp = _currentEmployee;
    final hasPrev = _previousBalance > 0;

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Container(
        width: 580,
        constraints: const BoxConstraints(maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Modal Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
              decoration: const BoxDecoration(
                color: Color(0xFF0F172A),
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFF4338CA),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.request_quote_outlined, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Add Staff Personal Loan',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        Text(
                          'Ledger: ${widget.monthDisplay} • Exclusive Diamond Products',
                          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Modal Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Error Notice
                    if (_errorMessage != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: Color(0xFFDC2626), size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(color: Color(0xFF991B1B), fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Employee Selector
                    const Text('Select Factory Employee', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFF1E293B))),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: _selectedEmpNo,
                          items: widget.factoryEmployees.map((e) {
                            return DropdownMenuItem<String>(
                              value: e['empNo'],
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 12,
                                    backgroundColor: const Color(0xFF4338CA),
                                    child: Text(
                                      e['name']!.isNotEmpty ? e['name']![0] : 'E',
                                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '${e['empNo']}  •  ${e['name']}',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A)),
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEEF2FF),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      e['dept']!,
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF4338CA)),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) {
                              setState(() {
                                _selectedEmpNo = val;
                                final ex = _existingLoan;
                                if (ex != null && ex.monthlyDeduction > 0) {
                                  _deductionCtrl.text = ex.monthlyDeduction.round().toString();
                                }
                              });
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Existing Loan Status Notice
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: hasPrev ? const Color(0xFFFFFBEB) : const Color(0xFFF0FDF4),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: hasPrev ? const Color(0xFFFDE68A) : const Color(0xFFBBF7D0)),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            hasPrev ? Icons.account_balance_wallet_outlined : Icons.check_circle_outline,
                            size: 18,
                            color: hasPrev ? const Color(0xFFD97706) : const Color(0xFF059669),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              hasPrev
                                  ? 'Active Loan Found: Previous outstanding balance is ₹ ${_fmt.format(_previousBalance)}. Any new sanctioned amount will be added to this previous balance.'
                                  : 'No existing active loan. This will create a fresh loan account for ${emp['name']}.',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: hasPrev ? const Color(0xFF92400E) : const Color(0xFF166534),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Loan Sanctioned & Monthly Deduction Inputs
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('New Loan Sanctioned (₹) *', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFF1E293B))),
                              const SizedBox(height: 6),
                              TextField(
                                controller: _sanctionedCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: false),
                                decoration: InputDecoration(
                                  hintText: 'e.g. 50000',
                                  prefixText: '₹ ',
                                  prefixStyle: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Monthly Deduction (₹) *', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFF1E293B))),
                              const SizedBox(height: 6),
                              TextField(
                                controller: _deductionCtrl,
                                keyboardType: const TextInputType.numberWithOptions(decimal: false),
                                decoration: InputDecoration(
                                  hintText: 'e.g. 1000',
                                  prefixText: '₹ ',
                                  prefixStyle: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Notes / Purpose
                    const Text('Purpose / Remarks', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFF1E293B))),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _notesCtrl,
                      decoration: InputDecoration(
                        hintText: 'e.g. Medical Advance / Personal Assistance',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // Live Real-Time Ledger Preview
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.calculate_outlined, size: 16, color: Color(0xFF4338CA)),
                              SizedBox(width: 6),
                              Text('LEDGER AUDIT PREVIEW (IMMEDIATE STATEMENT SYNC)', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF4338CA), letterSpacing: 0.5)),
                            ],
                          ),
                          const Divider(height: 16, color: Color(0xFFE2E8F0)),
                          _previewRow('Carried Previous Balance:', '₹ ${_fmt.format(_previousBalance)}'),
                          _previewRow('+ Additional Sanctioned:', '₹ ${_fmt.format(_sanctionedInput)}', highlightColor: const Color(0xFF2563EB)),
                          _previewRow('= Total Sanctioned Ledger:', '₹ ${_fmt.format(_totalSanctioned)}', isBold: true),
                          _previewRow('- Monthly Salary Deduction:', '₹ ${_fmt.format(_deductionInput)}', highlightColor: const Color(0xFFDC2626)),
                          const Divider(height: 12, color: Color(0xFFE2E8F0)),
                          _previewRow(
                            'Resulting Closing Balance:',
                            '₹ ${_fmt.format(_newClosingBalance)}',
                            isBold: true,
                            highlightColor: const Color(0xFF059669),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEEF2FF),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.info_outline, size: 14, color: Color(0xFF4338CA)),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    '₹ ${_fmt.format(_deductionInput)} will automatically reflect as Loan Deduction in the 24-Column Salary Statement for ${widget.monthDisplay}.',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF3730A3)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Modal Footer Actions
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
                color: const Color(0xFFF8FAFC),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _submitting ? null : _handleSubmit,
                    icon: _submitting
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.check, size: 16),
                    label: Text(_submitting ? 'Saving...' : 'Sanction & Add Loan'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4338CA),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _previewRow(String label, String value, {bool isBold = false, Color? highlightColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
              color: const Color(0xFF475569),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: isBold ? FontWeight.w900 : FontWeight.w700,
              color: highlightColor ?? const Color(0xFF0F172A),
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}

class _ManageStaffLoanDialog extends StatefulWidget {
  final String monthKey;
  final String monthDisplay;
  final List<PersonalLoanRecord> existingLoans;
  final PersonalLoanRecord? preselectedLoan;
  final ValueChanged<String> onSuccess;

  const _ManageStaffLoanDialog({
    required this.monthKey,
    required this.monthDisplay,
    required this.existingLoans,
    this.preselectedLoan,
    required this.onSuccess,
  });

  @override
  State<_ManageStaffLoanDialog> createState() => _ManageStaffLoanDialogState();
}

class _ManageStaffLoanDialogState extends State<_ManageStaffLoanDialog> {
  final ApiService _api = ApiService();
  final NumberFormat _fmt = NumberFormat('#,##,##0', 'en_IN');

  late String _selectedEmpNo;
  final TextEditingController _settlementCtrl = TextEditingController();
  final TextEditingController _newDeductionCtrl = TextEditingController();
  final TextEditingController _notesCtrl = TextEditingController();

  bool _isFullyClosed = false;
  bool _submitting = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    if (widget.preselectedLoan != null) {
      _selectedEmpNo = widget.preselectedLoan!.empNo;
    } else if (widget.existingLoans.isNotEmpty) {
      _selectedEmpNo = widget.existingLoans.first.empNo;
    } else {
      _selectedEmpNo = '';
    }
    _initForSelectedEmployee();
    _settlementCtrl.addListener(() => setState(() {}));
    _newDeductionCtrl.addListener(() => setState(() {}));
  }

  void _initForSelectedEmployee() {
    final loan = _currentLoan;
    if (loan != null) {
      _isFullyClosed = loan.closingBalance <= 0;
      _settlementCtrl.text = '';
      _newDeductionCtrl.text = loan.monthlyDeduction.round().toString();
      _notesCtrl.text = _isFullyClosed ? 'Loan pre-closed and settled' : 'Loan adjustment';
    }
  }

  @override
  void dispose() {
    _settlementCtrl.dispose();
    _newDeductionCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  PersonalLoanRecord? get _currentLoan {
    for (final l in widget.existingLoans) {
      if (l.empNo == _selectedEmpNo) return l;
    }
    return null;
  }

  double get _currentBalance {
    final l = _currentLoan;
    if (l == null) return 0.0;
    return l.previousBalance > 0 ? l.previousBalance : l.closingBalance;
  }

  double get _currentDeduction {
    return _currentLoan?.monthlyDeduction ?? 0.0;
  }

  double get _settlementInput {
    return double.tryParse(_settlementCtrl.text.replaceAll(',', '').trim()) ?? 0.0;
  }

  double get _effectiveSettlement {
    if (_isFullyClosed) return _currentBalance;
    return _settlementInput.clamp(0.0, _currentBalance);
  }

  double get _remainingPrincipal {
    return max(0.0, _currentBalance - _effectiveSettlement);
  }

  double get _effectiveNewDeduction {
    if (_isFullyClosed || _remainingPrincipal <= 0) return 0.0;
    return double.tryParse(_newDeductionCtrl.text.replaceAll(',', '').trim()) ?? _currentDeduction;
  }

  double get _resultingClosingBalance {
    if (_isFullyClosed || _remainingPrincipal <= 0) return 0.0;
    return max(0.0, _remainingPrincipal - _effectiveNewDeduction);
  }

  Future<void> _handleSubmit() async {
    final loan = _currentLoan;
    if (loan == null) return;

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });

    try {
      final res = await _api.settleOrAdjustPersonalLoan(
        empNo: loan.empNo,
        month: widget.monthKey,
        settlementAmount: _effectiveSettlement,
        newMonthlyDeduction: _effectiveNewDeduction,
        isFullyClosed: _isFullyClosed || _remainingPrincipal <= 0,
        notes: _notesCtrl.text.trim(),
      );

      if (mounted) {
        if (res['success'] == true) {
          Navigator.of(context).pop();
          final actionMsg = _isFullyClosed || _remainingPrincipal <= 0
              ? 'Staff loan for ${loan.employeeName} closed & settled successfully!'
              : 'Staff loan updated: ₹ ${_fmt.format(_effectiveSettlement)} settled, monthly deduction set to ₹ ${_fmt.format(_effectiveNewDeduction)}.';
          widget.onSuccess(actionMsg);
        } else {
          setState(() {
            _submitting = false;
            _errorMessage = res['error']?.toString() ?? 'Failed to update staff loan.';
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _errorMessage = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final loan = _currentLoan;

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Container(
        width: 620,
        constraints: const BoxConstraints(maxHeight: 760),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Modal Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
              decoration: const BoxDecoration(
                color: Color(0xFF0F172A),
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F766E),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.price_check, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Close / Settle Staff Loan',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        Text(
                          'Pre-closure, Settlement & Monthly Deduction Adjustments • ${widget.monthDisplay}',
                          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white70, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),

            // Modal Body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Error Notice
                    if (_errorMessage != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 16),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFFECACA)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.error_outline, color: Color(0xFFDC2626), size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(color: Color(0xFF991B1B), fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),

                    // Employee Selector / Display
                    const Text('Staff Member Account', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFF1E293B))),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          value: _selectedEmpNo.isNotEmpty ? _selectedEmpNo : null,
                          items: widget.existingLoans.map((l) {
                            return DropdownMenuItem<String>(
                              value: l.empNo,
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 12,
                                    backgroundColor: const Color(0xFF4338CA),
                                    child: Text(
                                      l.employeeName.isNotEmpty ? l.employeeName[0] : 'E',
                                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    '${l.empNo}  •  ${l.employeeName}',
                                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF0F172A)),
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEEF2FF),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      l.department,
                                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF4338CA)),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null && val != _selectedEmpNo) {
                              setState(() {
                                _selectedEmpNo = val;
                                _initForSelectedEmployee();
                              });
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Current Loan Status Snapshot
                    if (loan != null)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _miniKpi('TOTAL SANCTIONED', '₹ ${_fmt.format(loan.loanSanctioned)}', const Color(0xFF334155)),
                            _miniKpi('CURRENT BALANCE', '₹ ${_fmt.format(_currentBalance)}', const Color(0xFF4338CA)),
                            _miniKpi('CURRENT DEDUCTION', '₹ ${_fmt.format(loan.monthlyDeduction)}', const Color(0xFFD97706)),
                            _miniKpi('STATUS', loan.status, loan.closingBalance <= 0 ? const Color(0xFF059669) : const Color(0xFF2563EB)),
                          ],
                        ),
                      ),
                    const SizedBox(height: 18),

                    // OPTION 1: PRE-CLOSE / PAY OFF LOAN (SETTLEMENT)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.check_circle_outline, size: 18, color: Color(0xFF059669)),
                              const SizedBox(width: 8),
                              const Text(
                                'Option 1: Close / Pre-Close Loan (Lumpsum Repayment)',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF0F172A)),
                              ),
                              const Spacer(),
                              Switch(
                                value: _isFullyClosed,
                                activeThumbColor: const Color(0xFF059669),
                                onChanged: (val) {
                                  setState(() {
                                    _isFullyClosed = val;
                                    if (val) {
                                      _settlementCtrl.text = _currentBalance.round().toString();
                                      _newDeductionCtrl.text = '0';
                                      _notesCtrl.text = 'Full loan pre-closure and settlement';
                                    } else {
                                      _settlementCtrl.text = '';
                                      _newDeductionCtrl.text = (loan?.monthlyDeduction ?? 1000).round().toString();
                                    }
                                  });
                                },
                              ),
                              const Text('Close in Full', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF065F46))),
                            ],
                          ),
                          const Divider(height: 16),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Repayment / Closing Amount (₹)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _settlementCtrl,
                                      enabled: !_isFullyClosed,
                                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                                      decoration: InputDecoration(
                                        hintText: _isFullyClosed ? '₹ ${_fmt.format(_currentBalance)} (Paid in Full)' : 'e.g. ${_currentBalance.round()}',
                                        prefixText: '₹ ',
                                        prefixStyle: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                        filled: true,
                                        fillColor: _isFullyClosed ? const Color(0xFFF1F5F9) : Colors.white,
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              Padding(
                                padding: const EdgeInsets.only(top: 22),
                                child: OutlinedButton.icon(
                                  onPressed: () {
                                    setState(() {
                                      _isFullyClosed = true;
                                      _settlementCtrl.text = _currentBalance.round().toString();
                                      _newDeductionCtrl.text = '0';
                                      _notesCtrl.text = 'Full loan pre-closure and settlement';
                                    });
                                  },
                                  icon: const Icon(Icons.verified, size: 14, color: Color(0xFF059669)),
                                  label: Text('Pay Full ₹ ${_fmt.format(_currentBalance)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF065F46))),
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(color: Color(0xFF059669)),
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const Icon(Icons.info_outline, size: 14, color: Color(0xFF64748B)),
                              const SizedBox(width: 6),
                              Text(
                                'Remaining Principal after payment: ₹ ${_fmt.format(_remainingPrincipal)}',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: _remainingPrincipal <= 0 ? const Color(0xFF059669) : const Color(0xFF1E293B),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // OPTION 2: CHANGE / INCREASE MONTHLY DEDUCTION
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.tune, size: 18, color: Color(0xFF4338CA)),
                              SizedBox(width: 8),
                              Text(
                                'Option 2: Change / Increase Monthly Deduction',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF0F172A)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Staff can increase monthly deduction to clear loan faster, or change it post pre-closure.',
                            style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                          ),
                          const Divider(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text('Monthly Salary Deduction (₹) *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: _newDeductionCtrl,
                                      enabled: !_isFullyClosed && _remainingPrincipal > 0,
                                      keyboardType: const TextInputType.numberWithOptions(decimal: false),
                                      decoration: InputDecoration(
                                        hintText: _isFullyClosed ? '₹ 0 (Loan Closed)' : 'e.g. ${_currentDeduction.round()}',
                                        prefixText: '₹ ',
                                        prefixStyle: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                        filled: true,
                                        fillColor: (_isFullyClosed || _remainingPrincipal <= 0) ? const Color(0xFFF1F5F9) : Colors.white,
                                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (!_isFullyClosed && _remainingPrincipal > 0) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                _quickChip('Keep (₹ ${_fmt.format(_currentDeduction)})', _currentDeduction.round().toString()),
                                _quickChip('+ ₹ 500', (_currentDeduction + 500).round().toString()),
                                _quickChip('+ ₹ 1,000', (_currentDeduction + 1000).round().toString()),
                                _quickChip('Double (₹ ${_fmt.format(_currentDeduction * 2)})', (_currentDeduction * 2).round().toString()),
                                _quickChip('Zero (₹ 0)', '0'),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Remarks / Notes
                    const Text('Reason / Remarks', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5, color: Color(0xFF1E293B))),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _notesCtrl,
                      decoration: InputDecoration(
                        hintText: 'e.g. Pre-closure lumpsum paid via cash/cheque / Increased monthly deduction',
                        filled: true,
                        fillColor: const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 18),

                    // LIVE REAL-TIME LEDGER & STATEMENT PREVIEW
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Row(
                            children: [
                              Icon(Icons.calculate_outlined, size: 16, color: Color(0xFF0F766E)),
                              SizedBox(width: 6),
                              Text('LIVE SETTLEMENT AUDIT BREAKDOWN', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF0F766E), letterSpacing: 0.5)),
                            ],
                          ),
                          const Divider(height: 16, color: Color(0xFFE2E8F0)),
                          _previewRow('Current Starting Balance:', '₹ ${_fmt.format(_currentBalance)}'),
                          _previewRow('- Pre-Closure / Settle Payment:', '₹ ${_fmt.format(_effectiveSettlement)}', highlightColor: const Color(0xFF059669)),
                          _previewRow('= Remaining Principal Balance:', '₹ ${_fmt.format(_remainingPrincipal)}', isBold: true),
                          _previewRow('- Monthly Salary Deduction:', '₹ ${_fmt.format(_effectiveNewDeduction)}', highlightColor: const Color(0xFFD97706)),
                          const Divider(height: 12, color: Color(0xFFE2E8F0)),
                          _previewRow(
                            'Resulting Closing Balance:',
                            '₹ ${_fmt.format(_resultingClosingBalance)}',
                            isBold: true,
                            highlightColor: _resultingClosingBalance <= 0 ? const Color(0xFF059669) : const Color(0xFF6D28D9),
                          ),
                          _previewRow(
                            'New Loan Status:',
                            _resultingClosingBalance <= 0 || _isFullyClosed ? 'CLOSED / SETTLED' : 'ACTIVE',
                            isBold: true,
                            highlightColor: _resultingClosingBalance <= 0 || _isFullyClosed ? const Color(0xFF059669) : const Color(0xFF2563EB),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFA7F3D0)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.sync_alt, size: 16, color: Color(0xFF059669)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Salary Statement for ${widget.monthDisplay} will automatically sync loan deduction to ₹ ${_fmt.format(_effectiveNewDeduction)}.',
                                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF065F46)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Modal Footer Actions
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
                color: const Color(0xFFF8FAFC),
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: _submitting ? null : () => Navigator.of(context).pop(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: const Text('Cancel', style: TextStyle(color: Color(0xFF64748B), fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: _submitting ? null : _handleSubmit,
                    icon: _submitting
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Icon(_isFullyClosed || _resultingClosingBalance <= 0 ? Icons.check_circle : Icons.save, size: 16),
                    label: Text(_submitting
                        ? 'Updating...'
                        : (_isFullyClosed || _resultingClosingBalance <= 0 ? 'Close & Settle Loan' : 'Update & Settle Loan')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _isFullyClosed || _resultingClosingBalance <= 0 ? const Color(0xFF059669) : const Color(0xFF0F766E),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickChip(String label, String value) {
    return InkWell(
      onTap: () {
        setState(() {
          _newDeductionCtrl.text = value;
        });
      },
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFEEF2FF),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFC7D2FE)),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF4338CA)),
        ),
      ),
    );
  }

  Widget _miniKpi(String label, String value, Color color) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: Color(0xFF64748B))),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: color, fontFamily: 'monospace')),
      ],
    );
  }

  Widget _previewRow(String label, String value, {bool isBold = false, Color? highlightColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
              color: const Color(0xFF475569),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: isBold ? FontWeight.w900 : FontWeight.w700,
              color: highlightColor ?? const Color(0xFF0F172A),
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}
