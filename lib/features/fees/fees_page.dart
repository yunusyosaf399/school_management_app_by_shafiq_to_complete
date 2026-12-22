import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import '../../widgets/adaptive_row.dart';

import '../../database/app_database.dart';
import '../../services/fee_receipt_pdf_service.dart';
import '../../services/fee_service.dart';
import '../../services/fee_slip_pdf.dart';
import '../../services/fee_slip_service.dart';

class FeesPage extends StatefulWidget {
  const FeesPage({
    super.key,
  });

  @override
  State<FeesPage> createState() => _FeesPageState();
}

class _FeesPageState extends State<FeesPage> {
  final _workspace = AppDatabase.instance;
  final _feeService = FeeService.instance;
  final TextEditingController searchController =
      TextEditingController();

  final ScrollController _feeHorizontalScrollController =
      ScrollController();

  List<Map<String, Object?>> classes = [];
  List<Map<String, Object?>> sections = [];
  List<Map<String, Object?>> feeRecords = [];

  int? selectedClassId;
  int selectedSectionId = 0;

  int selectedMonth = DateTime.now().month;
  int selectedYear = DateTime.now().year;

  double? classMonthlyFee;
  double classDiscountPercentage = 0;

  double totalFee = 0;
  double totalPaid = 0;
  double totalBalance = 0;

  bool loading = true;
  bool loadingRecords = false;
  bool generatingFees = false;
  bool preparingSlip = false;

  @override
  void initState() {
    super.initState();

    _loadClasses();
  }

  @override
  void dispose() {
    searchController.dispose();
    _feeHorizontalScrollController.dispose();

    super.dispose();
  }

  // =====================================================
  // LOAD CLASSES
  // =====================================================

  Future<void> _loadClasses() async {
    try {
      await _feeService.initialize();

      final result =
          await _workspace.getClasses();

      if (!mounted) return;

      setState(() {
        classes = result;

        if (classes.isNotEmpty) {
          selectedClassId = _toInt(
            classes.first['id'],
          );
        }

        loading = false;
      });

      if (selectedClassId != null) {
        await _loadSections(
          resetSection: true,
        );

        await _loadFeeData();
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loading = false;
      });

      _showMessage(
        'Could not load Fees module: $e',
      );
    }
  }

  // =====================================================
  // LOAD SECTIONS
  // =====================================================

  Future<void> _loadSections({
    bool resetSection = false,
  }) async {
    final classId = selectedClassId;

    if (classId == null) {
      return;
    }

    try {
      final result =
          await _workspace
              .getSectionsForClass(
        classId,
      );

      if (!mounted) return;

      setState(() {
        sections = result;

        if (resetSection) {
          selectedSectionId = 0;
        }
      });
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Could not load sections: $e',
      );
    }
  }

  // =====================================================
  // LOAD FEE DATA
  // =====================================================

  Future<void> _loadFeeData() async {
    final classId = selectedClassId;

    if (classId == null) {
      return;
    }

    if (mounted) {
      setState(() {
        loadingRecords = true;
      });
    }

    try {
      final structure =
          await _feeService
              .getClassFeeStructure(
        classId,
      );

      final records =
          await _feeService
              .getMonthlyFeeRecords(
        classId: classId,
        sectionId:
            selectedSectionId > 0
                ? selectedSectionId
                : null,
        year: selectedYear,
        month: selectedMonth,
        search: searchController.text,
      );

      final summary =
          await _feeService
              .getMonthlySummary(
        classId: classId,
        sectionId:
            selectedSectionId > 0
                ? selectedSectionId
                : null,
        year: selectedYear,
        month: selectedMonth,
      );

      if (!mounted) return;

      setState(() {
        if (structure == null) {
          classMonthlyFee = null;
          classDiscountPercentage = 0;
        } else {
          classMonthlyFee = _toDouble(
            structure['monthly_fee'],
          );

          classDiscountPercentage =
              _toDouble(
            structure[
                'default_discount_percentage'],
          );
        }

        feeRecords = records;

        totalFee =
            summary['total_fee'] ??
                0;

        totalPaid =
            summary['total_paid'] ??
                0;

        totalBalance =
            summary['total_balance'] ??
                0;

        loadingRecords = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        loadingRecords = false;
      });

      _showMessage(
        'Could not load fee records: $e',
      );
    }
  }

  // =====================================================
  // CLASS CHANGE
  // =====================================================

  Future<void> _onClassChanged(
    int? value,
  ) async {
    if (value == null) {
      return;
    }

    setState(() {
      selectedClassId = value;
      selectedSectionId = 0;

      sections = [];
      feeRecords = [];

      classMonthlyFee = null;
      classDiscountPercentage = 0;

      totalFee = 0;
      totalPaid = 0;
      totalBalance = 0;
    });

    await _loadSections(
      resetSection: true,
    );

    await _loadFeeData();
  }

  // =====================================================
  // SECTION CHANGE
  // =====================================================

  Future<void> _onSectionChanged(
    int? value,
  ) async {
    setState(() {
      selectedSectionId =
          value ?? 0;
    });

    await _loadFeeData();
  }

  // =====================================================
  // MONTH CHANGE
  // =====================================================

  Future<void> _onMonthChanged(
    int? value,
  ) async {
    if (value == null) {
      return;
    }

    setState(() {
      selectedMonth = value;
    });

    await _loadFeeData();
  }

  // =====================================================
  // YEAR CHANGE
  // =====================================================

  Future<void> _onYearChanged(
    int? value,
  ) async {
    if (value == null) {
      return;
    }

    setState(() {
      selectedYear = value;
    });

    await _loadFeeData();
  }

  // =====================================================
  // SET CLASS FEE STRUCTURE
  // =====================================================

  Future<void> _setFeeStructure() async {
    final classId = selectedClassId;

    if (classId == null) {
      _showMessage(
        'Please select a class.',
      );

      return;
    }

    final result =
        await showDialog<
            _FeeStructureResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return _FeeStructureDialog(
          className:
              _selectedClassName(),
          currentFee:
              classMonthlyFee,
          currentDiscountPercentage:
              classDiscountPercentage,
        );
      },
    );

    if (result == null) {
      return;
    }

    try {
      await _feeService
          .saveClassFeeStructure(
        classId: classId,
        monthlyFee:
            result.monthlyFee,
        discountPercentage:
            result.discountPercentage,
      );

      if (!mounted) return;

      _showMessage(
        'Fee structure saved successfully.',
      );

      await _loadFeeData();
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Could not save fee structure: $e',
      );
    }
  }

  // =====================================================
  // GENERATE MONTHLY FEES
  // =====================================================

  Future<void> _generateMonthlyFees() async {
    final classId = selectedClassId;

    if (classId == null) {
      _showMessage(
        'Please select a class.',
      );

      return;
    }

    if (classMonthlyFee == null) {
      _showMessage(
        'Configure the class fee structure first.',
      );

      return;
    }

    final discountAmount =
        _calculateDiscount(
      classMonthlyFee!,
      classDiscountPercentage,
    );

    final netFee =
        classMonthlyFee! -
            discountAmount;

    final confirmed =
        await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Generate Monthly Fees',
          ),
          content: Text(
            'Generate ${_monthName(selectedMonth)} '
            '$selectedYear fee records for '
            '${_selectedClassName()}'
            '${_selectedSectionText()}?\n\n'
            'Monthly Fee: '
            '${_formatAmount(classMonthlyFee!)}\n'
            'Default Discount: '
            '${_formatPercentage(classDiscountPercentage)}\n'
            'Discount Amount: '
            '${_formatAmount(discountAmount)}\n'
            'Net Fee: '
            '${_formatAmount(netFee)}\n\n'
            'Existing records for this month '
            'will not be duplicated.',
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  false,
                );
              },
              child: const Text(
                'Cancel',
              ),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  true,
                );
              },
              icon: const Icon(
                Icons.receipt_long_outlined,
              ),
              label: const Text(
                'Generate',
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) {
      return;
    }

    setState(() {
      generatingFees = true;
    });

    try {
      final created =
          await _feeService
              .generateMonthlyFees(
        classId: classId,
        sectionId:
            selectedSectionId > 0
                ? selectedSectionId
                : null,
        year: selectedYear,
        month: selectedMonth,
      );

      if (!mounted) return;

      setState(() {
        generatingFees = false;
      });

      if (created == 0) {
        _showMessage(
          'No new records were created. '
          'The monthly fee records already exist.',
        );
      } else {
        _showMessage(
          '$created student fee record(s) '
          'generated successfully.',
        );
      }

      await _loadFeeData();
    } catch (e) {
      if (!mounted) return;

      setState(() {
        generatingFees = false;
      });

      _showMessage(
        'Could not generate monthly fees: $e',
      );
    }
  }

  // =====================================================
  // EDIT INDIVIDUAL STUDENT FEE
  // =====================================================

  Future<void> _editCharge(
    Map<String, Object?> record,
  ) async {
    final chargeId = _toInt(
      record['id'],
    );

    if (chargeId == null) {
      return;
    }

    final result =
        await showDialog<
            _ChargeEditResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return _ChargeEditDialog(
          studentName:
              _studentName(
            record,
          ),
          monthlyFee:
              _toDouble(
            record['monthly_fee'],
          ),
          discountPercentage:
              _toDouble(
            record[
                'discount_percentage'],
          ),
          otherCharges:
              _toDouble(
            record['other_charges'],
          ),
          notes:
              record['notes']
                      ?.toString() ??
                  '',
        );
      },
    );

    if (result == null) {
      return;
    }

    try {
      await _feeService
          .updateFeeCharge(
        chargeId: chargeId,
        discountPercentage:
            result.discountPercentage,
        otherCharges:
            result.otherCharges,
        notes: result.notes,
      );

      if (!mounted) return;

      _showMessage(
        'Student fee updated successfully.',
      );

      await _loadFeeData();
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Could not update fee: $e',
      );
    }
  }

  // =====================================================
  // RECORD PAYMENT
  // =====================================================

  Future<void> _recordPayment(
    Map<String, Object?> record,
  ) async {
    final chargeId =
        _toInt(
      record['id'],
    );

    if (chargeId == null) {
      return;
    }

    final balance =
        _toDouble(
      record['balance'],
    );

    if (balance <= 0.005) {
      _showMessage(
        'This fee has already been paid in full.',
      );

      return;
    }

    final result =
        await showDialog<
            _PaymentResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return _PaymentDialog(
          studentName:
              _studentName(
            record,
          ),
          feeMonth:
              record['fee_month']
                      ?.toString() ??
                  '',
          balance:
              balance,
        );
      },
    );

    if (result == null) {
      return;
    }

    try {
      final payment =
          await _feeService
              .recordPayment(
        chargeId:
            chargeId,
        amount:
            result.amount,
        paymentDate:
            result.paymentDate,
        paymentMethod:
            result.paymentMethod,
        referenceNo:
            result.referenceNo,
        notes:
            result.notes,
      );

      if (!mounted) return;

      final paymentId =
          _toInt(
        payment['payment_id'],
      );

      final receiptNo =
          payment['receipt_no']
                  ?.toString() ??
              '-';

      _showMessage(
        'Payment saved successfully.\n'
        'Receipt: $receiptNo',
      );

      await _loadFeeData();

      if (paymentId != null) {
        await _showReceiptActions(
          paymentId:
              paymentId,
          receiptNo:
              receiptNo,
        );
      }
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Could not save payment: $e',
      );
    }
  }

  // =====================================================
  // DOWNLOAD RECEIPT PDF
  // =====================================================

  Future<void> _openMonthlyFeeSlip() async {
    final through = DateTime(selectedYear, selectedMonth);
    setState(() => preparingSlip = true);
    try {
      final students = await _workspace.getStudents();
      if (!mounted) return;
      if (students.isEmpty) {
        _showMessage('Add a student before creating a fee slip.');
        return;
      }
      var search = '';
      final studentId = await showDialog<int>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) {
            final matching = students.where((student) {
              final searchable = [_studentName(student), student['admission_no'],
                student['class_name'], student['section']].join(' ').toLowerCase();
              return searchable.contains(search);
            }).toList();
            return AlertDialog(
              title: const Text('Monthly fee slip'),
              content: SizedBox(width: 420, height: 340, child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Billed through ${FeeSlipPdf.monthLabel(through)}'),
                  const SizedBox(height: 8),
                  TextField(
                    onChanged: (value) => update(() => search = value.trim().toLowerCase()),
                    decoration: const InputDecoration(
                      labelText: 'Search name or admission number',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(child: matching.isEmpty
                    ? const Center(child: Text('No matching students.'))
                    : ListView.builder(
                      itemCount: matching.length,
                      itemBuilder: (context, index) {
                        final student = matching[index];
                        return ListTile(
                          title: Text(_studentName(student)),
                          subtitle: Text("${student['admission_no']} | ${student['class_name']}"),
                          onTap: () => Navigator.pop(context, student['id'] as int),
                        );
                      },
                    )),
                ],
              )),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
              ],
            );
          },
        ),
      );
      if (!mounted || studentId == null) return;
      final slip = await FeeSlipService(_workspace).load(studentId: studentId, through: through);
      final pdf = await FeeSlipPdf.build(slip);
      if (!mounted) return;
      await Printing.layoutPdf(
        name: 'Monthly fee slip - ${slip.student['admission_no']} - ${FeeSlipPdf.monthLabel(through)}',
        onLayout: (_) => pdf,
      );
    } catch (e) {
      if (mounted) _showMessage('Could not generate the fee slip: $e');
    } finally {
      if (mounted) setState(() => preparingSlip = false);
    }
  }

  Future<void> _downloadReceipt(
    int paymentId,
  ) async {
    try {
      final path =
          await FeeReceiptPdfService
              .instance
              .saveFeeReceiptPdf(
        paymentId:
            paymentId,
      );

      if (!mounted) return;

      _showMessage(
        'Receipt PDF saved successfully.\n'
        '$path',
      );
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Could not save receipt PDF: $e',
      );
    }
  }

  // =====================================================
  // PRINT RECEIPT
  // =====================================================

  Future<void> _printReceipt(
    int paymentId,
  ) async {
    try {
      await FeeReceiptPdfService
          .instance
          .printFeeReceiptPdf(
        paymentId:
            paymentId,
      );
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Could not print receipt: $e',
      );
    }
  }

  // =====================================================
  // RECEIPT ACTION DIALOG
  // =====================================================

  Future<void> _showReceiptActions({
    required int paymentId,
    required String receiptNo,
  }) async {
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text(
            'Fee Receipt',
          ),
          content: SizedBox(
            width: 430,
            child: Column(
              mainAxisSize:
                  MainAxisSize.min,
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    CircleAvatar(
                      backgroundColor:
                          Color(
                        0xFFE8F5E9,
                      ),
                      child: Icon(
                        Icons.check_rounded,
                        color:
                            Color(
                          0xFF2E7D32,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 12,
                    ),
                    Expanded(
                      child: Text(
                        'Payment saved successfully.',
                        style:
                            TextStyle(
                          fontSize:
                              16,
                          fontWeight:
                              FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(
                  height: 18,
                ),
                Text(
                  'Receipt No.',
                  style: TextStyle(
                    color:
                        Colors.grey.shade600,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(
                  height: 3,
                ),
                SelectableText(
                  receiptNo,
                  style:
                      const TextStyle(
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),
                const SizedBox(
                  height: 18,
                ),
                const Text(
                  'You can download the receipt '
                  'as a PDF or print it now. '
                  'The same options are also '
                  'available in Payment History.',
                  style: TextStyle(
                    color: Colors.grey,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                );
              },
              child: const Text(
                'Close',
              ),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.pop(
                  dialogContext,
                );

                await _downloadReceipt(
                  paymentId,
                );
              },
              icon: const Icon(
                Icons.download_outlined,
              ),
              label: const Text(
                'Download PDF',
              ),
            ),
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(
                  dialogContext,
                );

                await _printReceipt(
                  paymentId,
                );
              },
              icon: const Icon(
                Icons.print_outlined,
              ),
              label: const Text(
                'Print Receipt',
              ),
            ),
          ],
        );
      },
    );
  }

  // =====================================================
  // PAYMENT HISTORY
  // =====================================================

  Future<void> _showPaymentHistory(
    Map<String, Object?> record,
  ) async {
    final chargeId =
        _toInt(
      record['id'],
    );

    if (chargeId == null) {
      return;
    }

    try {
      final payments =
          await _feeService
              .getPaymentHistory(
        chargeId,
      );

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            title: Text(
              'Payment History - '
              '${_studentName(record)}',
            ),
            content: SizedBox(
              width: 760,
              height: 440,
              child: payments.isEmpty
                  ? const Center(
                      child: Text(
                        'No payments recorded.',
                      ),
                    )
                  : ListView.separated(
                      itemCount:
                          payments.length,
                      separatorBuilder:
                          (
                        context,
                        index,
                      ) {
                        return const Divider();
                      },
                      itemBuilder:
                          (
                        context,
                        index,
                      ) {
                        final payment =
                            payments[index];

                        final reference =
                            payment[
                                        'reference_no']
                                    ?.toString()
                                    .trim() ??
                                '';

                        final paymentId =
                            _toInt(
                          payment['id'],
                        );

                        return ListTile(
                          leading:
                              const CircleAvatar(
                            child: Icon(
                              Icons
                                  .payments_outlined,
                            ),
                          ),
                          title: Text(
                            _formatAmount(
                              _toDouble(
                                payment[
                                    'amount'],
                              ),
                            ),
                            style:
                                const TextStyle(
                              fontWeight:
                                  FontWeight.bold,
                            ),
                          ),
                          subtitle: Text(
                            'Date: '
                            '${payment['payment_date'] ?? '-'}\n'
                            'Method: '
                            '${_capitalise(payment['payment_method']?.toString() ?? '')}\n'
                            'Receipt: '
                            '${payment['receipt_no'] ?? '-'}'
                            '${reference.isNotEmpty ? '\nReference: $reference' : ''}',
                          ),
                          isThreeLine:
                              true,
                          trailing:
                              paymentId ==
                                      null
                                  ? null
                                  : Row(
                                      mainAxisSize:
                                          MainAxisSize
                                              .min,
                                      children: [
                                        IconButton(
                                          tooltip:
                                              'Download Receipt PDF',
                                          onPressed:
                                              () {
                                            _downloadReceipt(
                                              paymentId,
                                            );
                                          },
                                          icon:
                                              const Icon(
                                            Icons
                                                .download_outlined,
                                          ),
                                        ),
                                        IconButton(
                                          tooltip:
                                              'Print Receipt',
                                          onPressed:
                                              () {
                                            _printReceipt(
                                              paymentId,
                                            );
                                          },
                                          icon:
                                              const Icon(
                                            Icons
                                                .print_outlined,
                                          ),
                                        ),
                                      ],
                                    ),
                        );
                      },
                    ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(
                    dialogContext,
                  );
                },
                child: const Text(
                  'Close',
                ),
              ),
            ],
          );
        },
      );
    } catch (e) {
      if (!mounted) return;

      _showMessage(
        'Could not load payment history: $e',
      );
    }
  }

  // =====================================================
  // MAIN BUILD
  // =====================================================

  @override
  Widget build(
    BuildContext context,
  ) {
    if (MediaQuery.sizeOf(context).width < 900) {
      return ListView(padding: const EdgeInsets.all(12), children: [
        _buildHeader(),
        const SizedBox(height: 12),
        if (loading) const Center(child: CircularProgressIndicator())
        else if (classes.isEmpty) _buildNoClasses()
        else ...[
          _buildFilters(), const SizedBox(height: 12), _buildSummary(),
          const SizedBox(height: 12),
          Text('${_monthName(selectedMonth)} $selectedYear Fee Records', style: const TextStyle(fontSize: 18,fontWeight: FontWeight.bold)),
          if (loadingRecords) const Center(child: CircularProgressIndicator())
          else if (feeRecords.isEmpty) _buildNoFeeRecords()
          else for (final record in feeRecords) Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_studentName(record), style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('Status: ${record['fee_status'] ?? 'Unpaid'}'),
            Text('Due: ${_formatAmount(_toDouble(record['total_fee']))} • Paid: ${_formatAmount(_toDouble(record['amount_paid']))}'),
            Text('Outstanding: ${_formatAmount(_toDouble(record['balance']))}'),
            Wrap(spacing: 4, children: [
              TextButton(onPressed: () => _editCharge(record), child: const Text('Edit charges')),
              FilledButton(onPressed: _toDouble(record['balance']) > 0.005 ? () => _recordPayment(record) : null, child: const Text('Receive')),
              TextButton(onPressed: () => _showPaymentHistory(record), child: const Text('History')),
            ]),
          ]))),
        ],
      ]);
    }
    return Container(
      color: const Color(
        0xFFF5F7FB,
      ),
      child: Column(
        children: [
          _buildHeader(),
          Expanded(
            child: loading
                ? const Center(
                    child:
                        CircularProgressIndicator(),
                  )
                : classes.isEmpty
                    ? _buildNoClasses()
                    : _buildBody(),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // HEADER
  // =====================================================

  Widget _buildHeader() {
    return Container(
      color: Colors.white,
      padding:
          const EdgeInsets.fromLTRB(
        28,
        22,
        28,
        18,
      ),
      child: AdaptiveRow(breakpoint: 950,
        children: [
          const Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Text(
                  'Fees',
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight:
                        FontWeight.bold,
                  ),
                ),
                SizedBox(
                  height: 4,
                ),
                Text(
                  'Manage class fee structures, '
                  'percentage discounts, payments '
                  'and dues.',
                  style: TextStyle(
                    color: Colors.grey,
                  ),
                ),
              ],
            ),
          ),
          OutlinedButton.icon(
            onPressed: loading || preparingSlip ? null : _openMonthlyFeeSlip,
            icon: const Icon(Icons.print_outlined),
            label: Text(preparingSlip ? 'Preparing slip...' : 'Monthly Fee Slip'),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            onPressed:
                selectedClassId == null
                    ? null
                    : _setFeeStructure,
            icon: const Icon(
              Icons.settings_outlined,
            ),
            label: const Text(
              'Fee Structure',
            ),
          ),
          const SizedBox(
            width: 10,
          ),
          FilledButton.icon(
            onPressed:
                generatingFees || selectedClassId == null ? null : _generateMonthlyFees,
            icon: generatingFees
                ? const SizedBox(
                    width: 17,
                    height: 17,
                    child:
                        CircularProgressIndicator(
                      strokeWidth: 2,
                    ),
                  )
                : const Icon(
                    Icons
                        .receipt_long_outlined,
                  ),
            label: Text(
              generatingFees
                  ? 'Generating...'
                  : 'Generate Monthly Fees',
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // BODY
  // =====================================================

  Widget _buildBody() {
    return Padding(
      padding: const EdgeInsets.all(
        24,
      ),
      child: Column(
        children: [
          _buildFilters(),
          const SizedBox(
            height: 14,
          ),
          _buildSummary(),
          const SizedBox(
            height: 14,
          ),
          Expanded(
            child:
                _buildFeeRecordsPanel(),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // FILTERS
  // =====================================================

  Widget _buildFilters() {
    final years =
        List<int>.generate(
      11,
      (index) =>
          DateTime.now().year -
          5 +
          index,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(
        18,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius:
            BorderRadius.circular(
          14,
        ),
        border: Border.all(
          color: const Color(
            0xFFE5E7EB,
          ),
        ),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment:
            WrapCrossAlignment.center,
        children: [
          // CLASS
          SizedBox(
            width: MediaQuery.sizeOf(context).width < 700 ? double.infinity : 260,
            child:
                DropdownButtonFormField<int>(
              isExpanded: true,
              key: ValueKey(
                'fee-class-$selectedClassId',
              ),
              initialValue:
                  selectedClassId,
              decoration:
                  const InputDecoration(
                labelText: 'Class',
                prefixIcon: Icon(
                  Icons.class_outlined,
                ),
              ),
              items: classes.map(
                (item) {
                  return DropdownMenuItem<
                      int>(
                    value: _toInt(
                      item['id'],
                    ),
                    child: Text(
                      item['class_name']
                              ?.toString() ??
                          '',
                    ),
                  );
                },
              ).toList(),
              onChanged:
                  _onClassChanged,
            ),
          ),

          // SECTION
          SizedBox(
            width: MediaQuery.sizeOf(context).width < 700 ? double.infinity : 260,
            child:
                DropdownButtonFormField<int>(
              isExpanded: true,
              key: ValueKey(
                'fee-section-'
                '$selectedClassId-'
                '$selectedSectionId',
              ),
              initialValue:
                  selectedSectionId,
              decoration:
                  const InputDecoration(
                labelText: 'Section',
                prefixIcon: Icon(
                  Icons
                      .account_tree_outlined,
                ),
              ),
              items: [
                const DropdownMenuItem<
                    int>(
                  value: 0,
                  child: Text(
                    'All Sections',
                  ),
                ),
                ...sections.map(
                  (section) {
                    return DropdownMenuItem<
                        int>(
                      value: _toInt(
                        section['id'],
                      ),
                      child: Text(
                        section[
                                    'section_name']
                                ?.toString() ??
                            '',
                      ),
                    );
                  },
                ),
              ],
              onChanged:
                  _onSectionChanged,
            ),
          ),

          // MONTH
          SizedBox(
            width: MediaQuery.sizeOf(context).width < 700 ? double.infinity : 260,
            child:
                DropdownButtonFormField<int>(
              isExpanded: true,
              key: ValueKey(
                'fee-month-$selectedMonth',
              ),
              initialValue:
                  selectedMonth,
              decoration:
                  const InputDecoration(
                labelText: 'Month',
                prefixIcon: Icon(
                  Icons
                      .calendar_month_outlined,
                ),
              ),
              items:
                  List.generate(
                12,
                (index) {
                  final month =
                      index + 1;

                  return DropdownMenuItem<
                      int>(
                    value: month,
                    child: Text(
                      _monthName(
                        month,
                      ),
                    ),
                  );
                },
              ),
              onChanged:
                  _onMonthChanged,
            ),
          ),

          // YEAR
          SizedBox(
            width: MediaQuery.sizeOf(context).width < 700 ? double.infinity : 160,
            child:
                DropdownButtonFormField<int>(
              isExpanded: true,
              key: ValueKey(
                'fee-year-$selectedYear',
              ),
              initialValue:
                  selectedYear,
              decoration:
                  const InputDecoration(
                labelText: 'Year',
              ),
              items: years.map(
                (year) {
                  return DropdownMenuItem<
                      int>(
                    value: year,
                    child: Text(
                      '$year',
                    ),
                  );
                },
              ).toList(),
              onChanged:
                  _onYearChanged,
            ),
          ),

          // SEARCH
          SizedBox(
            width: MediaQuery.sizeOf(context).width < 700 ? double.infinity : 260,
            child: TextField(
              controller:
                  searchController,
              onChanged: (_) {
                setState(() {});
              },
              onSubmitted: (_) {
                _loadFeeData();
              },
              decoration:
                  InputDecoration(
                labelText:
                    'Search Student',
                hintText:
                    'Name, admission or roll no.',
                prefixIcon:
                    const Icon(
                  Icons.search,
                ),
                suffixIcon:
                    searchController
                            .text
                            .isEmpty
                        ? null
                        : IconButton(
                            tooltip:
                                'Clear',
                            onPressed:
                                () {
                              searchController
                                  .clear();

                              setState(
                                () {},
                              );

                              _loadFeeData();
                            },
                            icon:
                                const Icon(
                              Icons.close,
                            ),
                          ),
              ),
            ),
          ),

          SizedBox(
            height: 52,
            child:
                OutlinedButton.icon(
              onPressed:
                  _loadFeeData,
              icon: const Icon(
                Icons.refresh_rounded,
              ),
              label: const Text(
                'Refresh',
              ),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // SUMMARY
  // =====================================================

  Widget _buildSummary() {
    return LayoutBuilder(
      builder: (
        context,
        constraints,
      ) {
        final width =
            constraints.maxWidth;

        final discountAmount =
            classMonthlyFee == null
                ? 0.0
                : _calculateDiscount(
                    classMonthlyFee!,
                    classDiscountPercentage,
                  );

        final netClassFee =
            classMonthlyFee == null
                ? 0.0
                : classMonthlyFee! -
                    discountAmount;

        final double cardWidth;

        if (width > 1250) {
          cardWidth =
              (width - 72) / 7;
        } else if (width > 900) {
          cardWidth =
              (width - 24) / 3;
        } else if (width > 600) {
          cardWidth =
              (width - 12) / 2;
        } else {
          cardWidth = width;
        }

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _FeeSummaryCard(
              width: cardWidth,
              title: 'Monthly Fee',
              value:
                  classMonthlyFee ==
                          null
                      ? 'Not Set'
                      : _formatAmount(
                          classMonthlyFee!,
                        ),
              icon: Icons
                  .price_change_outlined,
            ),
            _FeeSummaryCard(
              width: cardWidth,
              title:
                  'Default Discount',
              value:
                  classMonthlyFee ==
                          null
                      ? '-'
                      : _formatPercentage(
                          classDiscountPercentage,
                        ),
              icon:
                  Icons.percent_outlined,
            ),
            _FeeSummaryCard(
              width: cardWidth,
              title: 'Net Class Fee',
              value:
                  classMonthlyFee ==
                          null
                      ? '-'
                      : _formatAmount(
                          netClassFee,
                        ),
              icon: Icons
                  .request_quote_outlined,
            ),
            _FeeSummaryCard(
              width: cardWidth,
              title: 'Students',
              value:
                  '${feeRecords.length}',
              icon:
                  Icons.people_outline,
            ),
            _FeeSummaryCard(
              width: cardWidth,
              title: 'Receivable',
              value:
                  _formatAmount(
                totalFee,
              ),
              icon: Icons
                  .receipt_long_outlined,
            ),
            _FeeSummaryCard(
              width: cardWidth,
              title: 'Collected',
              value:
                  _formatAmount(
                totalPaid,
              ),
              icon:
                  Icons.payments_outlined,
            ),
            _FeeSummaryCard(
              width: cardWidth,
              title: 'Outstanding',
              value:
                  _formatAmount(
                totalBalance,
              ),
              icon: Icons
                  .account_balance_wallet_outlined,
            ),
          ],
        );
      },
    );
  }

  // =====================================================
  // FEE RECORDS PANEL
  // =====================================================

  Widget _buildFeeRecordsPanel() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius:
            BorderRadius.circular(
          14,
        ),
        border: Border.all(
          color: const Color(
            0xFFE5E7EB,
          ),
        ),
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding:
                const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 14,
            ),
            decoration:
                const BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: Color(
                    0xFFE5E7EB,
                  ),
                ),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${_monthName(selectedMonth)} '
                    '$selectedYear Fee Records',
                    style:
                        const TextStyle(
                      fontSize: 16,
                      fontWeight:
                          FontWeight.bold,
                    ),
                  ),
                ),
                if (classMonthlyFee !=
                    null)
                  Text(
                    'Fee: '
                    '${_formatAmount(classMonthlyFee!)}'
                    '   •   Discount: '
                    '${_formatPercentage(classDiscountPercentage)}',
                    style:
                        const TextStyle(
                      color: Colors.grey,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: loadingRecords
                ? const Center(
                    child:
                        CircularProgressIndicator(),
                  )
                : feeRecords.isEmpty
                    ? _buildNoFeeRecords()
                    : _buildFeeTable(),
          ),
        ],
      ),
    );
  }

 // =====================================================
// FEE TABLE
// =====================================================

Widget _buildFeeTable() {
  return LayoutBuilder(
    builder: (
      context,
      constraints,
    ) {
      return Scrollbar(
        controller: _feeHorizontalScrollController,
        thumbVisibility: true,
        trackVisibility: true,
        scrollbarOrientation: ScrollbarOrientation.bottom,
        child: SingleChildScrollView(
          controller: _feeHorizontalScrollController,
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: constraints.maxWidth,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.vertical,
              child: DataTable(
                headingRowHeight: 54,
                dataRowMinHeight: 66,
                dataRowMaxHeight: 80,
                horizontalMargin: 16,
                columnSpacing: 22,

                headingTextStyle: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                  color: Color(
                    0xFF374151,
                  ),
                ),

                columns: const [
                  // =================================================
                  // #
                  // =================================================

                  DataColumn(
                    label: SizedBox(
                      width: 30,
                      child: Text(
                        '#',
                      ),
                    ),
                  ),

                  // =================================================
                  // STUDENT
                  // =================================================

                  DataColumn(
                    label: SizedBox(
                      width: 190,
                      child: Text(
                        'Student',
                      ),
                    ),
                  ),

                  // =================================================
                  // CLASS / SECTION
                  // =================================================

                  DataColumn(
                    label: SizedBox(
                      width: 120,
                      child: Text(
                        'Class / Section',
                      ),
                    ),
                  ),

                  // =================================================
                  // MONTHLY FEE
                  // =================================================

                  DataColumn(
                    numeric: true,
                    label: SizedBox(
                      width: 85,
                      child: Text(
                        'Monthly Fee',
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ),

                  // =================================================
                  // DISCOUNT %
                  // =================================================

                  DataColumn(
                    numeric: true,
                    label: SizedBox(
                      width: 75,
                      child: Text(
                        'Discount %',
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ),

                  // =================================================
                  // DISCOUNT AMOUNT
                  // =================================================

                  DataColumn(
                    numeric: true,
                    label: SizedBox(
                      width: 90,
                      child: Text(
                        'Discount Amt',
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ),

                  // =================================================
                  // OTHER CHARGES
                  // =================================================

                  DataColumn(
                    numeric: true,
                    label: SizedBox(
                      width: 70,
                      child: Text(
                        'Other',
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ),

                  // =================================================
                  // NET FEE
                  // =================================================

                  DataColumn(
                    numeric: true,
                    label: SizedBox(
                      width: 80,
                      child: Text(
                        'Net Fee',
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ),

                  // =================================================
                  // PAID
                  // =================================================

                  DataColumn(
                    numeric: true,
                    label: SizedBox(
                      width: 80,
                      child: Text(
                        'Paid',
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ),

                  // =================================================
                  // BALANCE
                  // =================================================

                  DataColumn(
                    numeric: true,
                    label: SizedBox(
                      width: 80,
                      child: Text(
                        'Balance',
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ),

                  // =================================================
                  // STATUS
                  // =================================================

                  DataColumn(
                    label: SizedBox(
                      width: 78,
                      child: Text(
                        'Status',
                      ),
                    ),
                  ),

                  // =================================================
                  // ACTIONS
                  // =================================================

                  DataColumn(
                    label: SizedBox(
                      width: 125,
                      child: Text(
                        'Actions',
                      ),
                    ),
                  ),
                ],

                rows: List.generate(
                  feeRecords.length,
                  (
                    index,
                  ) {
                    return _buildFeeRow(
                      feeRecords[index],
                      index,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

// =====================================================
// FEE ROW
// =====================================================

DataRow _buildFeeRow(
  Map<String, Object?> record,
  int index,
) {
  final status =
      record['fee_status']?.toString() ??
          'Unpaid';

  final monthlyFee = _toDouble(
    record['monthly_fee'],
  );

  final discountPercentage = _toDouble(
    record['discount_percentage'],
  );

  final discountAmount = _toDouble(
    record['discount_amount'],
  );

  final otherCharges = _toDouble(
    record['other_charges'],
  );

  final netFee = _toDouble(
    record['total_fee'],
  );

  final amountPaid = _toDouble(
    record['amount_paid'],
  );

  final balance = _toDouble(
    record['balance'],
  );

  return DataRow(
    cells: [
      // =================================================
      // #
      // =================================================

      DataCell(
        SizedBox(
          width: 30,
          child: Text(
            '${index + 1}',
          ),
        ),
      ),

      // =================================================
      // STUDENT
      // =================================================

      DataCell(
        SizedBox(
          width: 190,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _studentName(
                  record,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),

              const SizedBox(
                height: 3,
              ),

              Text(
                'Adm: ${record['admission_no'] ?? '-'}'
                '   Roll: ${record['roll_no'] ?? '-'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  color: Colors.grey,
                ),
              ),

              _fatherNameWidget(
                record,
              ),
            ],
          ),
        ),
      ),

      // =================================================
      // CLASS / SECTION
      // =================================================

      DataCell(
        SizedBox(
          width: 120,
          child: Text(
            '${record['class_name'] ?? '-'}'
            '${_sectionSuffix(record['section_name'])}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),

      // =================================================
      // MONTHLY FEE
      // =================================================

      DataCell(
        SizedBox(
          width: 85,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              _formatAmount(
                monthlyFee,
              ),
            ),
          ),
        ),
      ),

      // =================================================
      // DISCOUNT %
      // =================================================

      DataCell(
        SizedBox(
          width: 75,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              _formatPercentage(
                discountPercentage,
              ),
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Color(
                  0xFF4F46E5,
                ),
              ),
            ),
          ),
        ),
      ),

      // =================================================
      // DISCOUNT AMOUNT
      // =================================================

      DataCell(
        SizedBox(
          width: 90,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              _formatAmount(
                discountAmount,
              ),
            ),
          ),
        ),
      ),

      // =================================================
      // OTHER CHARGES
      // =================================================

      DataCell(
        SizedBox(
          width: 70,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              _formatAmount(
                otherCharges,
              ),
            ),
          ),
        ),
      ),

      // =================================================
      // NET FEE
      // =================================================

      DataCell(
        SizedBox(
          width: 80,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              _formatAmount(
                netFee,
              ),
              style: const TextStyle(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),

      // =================================================
      // PAID
      // =================================================

      DataCell(
        SizedBox(
          width: 80,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              _formatAmount(
                amountPaid,
              ),
              style: TextStyle(
                fontWeight: amountPaid > 0.005
                    ? FontWeight.w600
                    : FontWeight.normal,
                color: amountPaid > 0.005
                    ? const Color(
                        0xFF2E7D32,
                      )
                    : Colors.black87,
              ),
            ),
          ),
        ),
      ),

      // =================================================
      // BALANCE
      // =================================================

      DataCell(
        SizedBox(
          width: 80,
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              _formatAmount(
                balance,
              ),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: balance > 0.005
                    ? Colors.deepOrange
                    : const Color(
                        0xFF2E7D32,
                      ),
              ),
            ),
          ),
        ),
      ),

      // =================================================
      // STATUS
      // =================================================

      DataCell(
        SizedBox(
          width: 78,
          child: Align(
            alignment: Alignment.centerLeft,
            child: _FeeStatusBadge(
              status: status,
            ),
          ),
        ),
      ),

      // =================================================
      // ACTIONS
      // =================================================

      DataCell(
        SizedBox(
          width: 125,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // -----------------------------------------
              // EDIT DISCOUNT / OTHER CHARGES
              // -----------------------------------------

              IconButton(
                tooltip:
                    'Individual Discount / Charges',
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  _editCharge(
                    record,
                  );
                },
                icon: const Icon(
                  Icons.edit_outlined,
                  size: 20,
                ),
              ),

              // -----------------------------------------
              // RECEIVE PAYMENT
              // -----------------------------------------

              IconButton(
                tooltip: balance > 0.005
                    ? 'Receive Payment'
                    : 'Paid in Full',
                visualDensity: VisualDensity.compact,
                onPressed: balance > 0.005
                    ? () {
                        _recordPayment(
                          record,
                        );
                      }
                    : null,
                icon: Icon(
                  balance > 0.005
                      ? Icons.payments_outlined
                      : Icons.check_circle_outline,
                  size: 20,
                  color: balance <= 0.005
                      ? const Color(
                          0xFF2E7D32,
                        )
                      : null,
                ),
              ),

              // -----------------------------------------
              // PAYMENT HISTORY
              // -----------------------------------------

              IconButton(
                tooltip: 'Payment History',
                visualDensity: VisualDensity.compact,
                onPressed: () {
                  _showPaymentHistory(
                    record,
                  );
                },
                icon: const Icon(
                  Icons.history_rounded,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

// =====================================================
// FATHER NAME WIDGET
// =====================================================

Widget _fatherNameWidget(
  Map<String, Object?> record,
) {
  final name = _fatherName(
    record,
  );

  if (name.isEmpty) {
    return const SizedBox.shrink();
  }

  return Text(
    'Father: $name',
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: const TextStyle(
      fontSize: 10,
      color: Colors.grey,
    ),
  );
}
  // =====================================================
  // EMPTY FEE RECORDS
  // =====================================================

  Widget _buildNoFeeRecords() {
    return Center(
      child: Column(
        mainAxisSize:
            MainAxisSize.min,
        children: [
          const Icon(
            Icons
                .receipt_long_outlined,
            size: 60,
            color: Colors.grey,
          ),
          const SizedBox(
            height: 12,
          ),
          const Text(
            'No monthly fee records found.',
            style: TextStyle(
              fontSize: 17,
              fontWeight:
                  FontWeight.w600,
            ),
          ),
          const SizedBox(
            height: 5,
          ),
          Text(
            classMonthlyFee == null
                ? 'Set the class fee structure first.'
                : 'Generate fee records for '
                    '${_monthName(selectedMonth)} '
                    '$selectedYear.',
            style: const TextStyle(
              color: Colors.grey,
            ),
          ),
          const SizedBox(
            height: 16,
          ),
          if (classMonthlyFee ==
              null)
            OutlinedButton.icon(
              onPressed:
                  _setFeeStructure,
              icon: const Icon(
                Icons
                    .settings_outlined,
              ),
              label: const Text(
                'Fee Structure',
              ),
            )
          else
            FilledButton.icon(
              onPressed:
                  generatingFees
                      ? null
                      : _generateMonthlyFees,
              icon: const Icon(
                Icons
                    .receipt_long_outlined,
              ),
              label: const Text(
                'Generate Fees',
              ),
            ),
        ],
      ),
    );
  }

  // =====================================================
  // NO CLASSES
  // =====================================================

  Widget _buildNoClasses() {
    return const Center(
      child: Column(
        mainAxisSize:
            MainAxisSize.min,
        children: [
          Icon(
            Icons.class_outlined,
            size: 60,
            color: Colors.grey,
          ),
          SizedBox(
            height: 12,
          ),
          Text(
            'No classes found.',
            style: TextStyle(
              fontSize: 18,
              fontWeight:
                  FontWeight.bold,
            ),
          ),
          SizedBox(
            height: 5,
          ),
          Text(
            'Create a class before '
            'configuring student fees.',
            style: TextStyle(
              color: Colors.grey,
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================
  // HELPERS
  // =====================================================

  String _selectedClassName() {
    final classId =
        selectedClassId;

    if (classId == null) {
      return 'Class';
    }

    for (final item in classes) {
      if (_toInt(
            item['id'],
          ) ==
          classId) {
        return item['class_name']
                ?.toString() ??
            'Class';
      }
    }

    return 'Class';
  }

  String _selectedSectionText() {
    if (selectedSectionId == 0) {
      return ' - All Sections';
    }

    for (final section in sections) {
      if (_toInt(
            section['id'],
          ) ==
          selectedSectionId) {
        final name =
            section['section_name']
                    ?.toString() ??
                '';

        return name.isEmpty
            ? ''
            : ' - Section $name';
      }
    }

    return '';
  }

  String _studentName(
    Map<String, Object?> record,
  ) {
    final fullName =
        record['student_name']
                ?.toString()
                .trim() ??
            '';

    if (fullName.isNotEmpty) {
      return fullName;
    }

    final first =
        record[
                    'student_first_name']
                ?.toString()
                .trim() ??
            '';

    final last =
        record[
                    'student_last_name']
                ?.toString()
                .trim() ??
            '';

    final result = [
      first,
      last,
    ].where(
      (value) =>
          value.isNotEmpty,
    ).join(
      ' ',
    );

    return result.isEmpty
        ? 'Unknown Student'
        : result;
  }

  String _fatherName(
    Map<String, Object?> record,
  ) {
    final fullName =
        record['father_name']
                ?.toString()
                .trim() ??
            '';

    if (fullName.isNotEmpty) {
      return fullName;
    }

    final first =
        record['father_first_name']
                ?.toString()
                .trim() ??
            '';

    final last =
        record['father_last_name']
                ?.toString()
                .trim() ??
            '';

    return [
      first,
      last,
    ].where(
      (value) =>
          value.isNotEmpty,
    ).join(
      ' ',
    );
  }

  String _sectionSuffix(
    Object? value,
  ) {
    final section =
        value
                ?.toString()
                .trim() ??
            '';

    return section.isEmpty
        ? ''
        : ' / $section';
  }

  int? _toInt(
    Object? value,
  ) {
    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    return int.tryParse(
      value?.toString() ?? '',
    );
  }

  double _toDouble(
    Object? value,
  ) {
    if (value is double) {
      return value;
    }

    if (value is int) {
      return value.toDouble();
    }

    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(
          value?.toString() ?? '',
        ) ??
        0;
  }

  double _calculateDiscount(
    double monthlyFee,
    double percentage,
  ) {
    return monthlyFee *
        percentage /
        100;
  }

  String _formatAmount(
    double value,
  ) {
    return value.toStringAsFixed(
      2,
    );
  }

  String _formatPercentage(
    double value,
  ) {
    if (value ==
        value.roundToDouble()) {
      return '${value.toStringAsFixed(0)}%';
    }

    return '${value.toStringAsFixed(2)}%';
  }

  String _capitalise(
    String value,
  ) {
    final clean =
        value.trim();

    if (clean.isEmpty) {
      return '-';
    }

    return '${clean[0].toUpperCase()}'
        '${clean.substring(1)}';
  }

  void _showMessage(
    String message,
  ) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(
      SnackBar(
        content: Text(
          message,
        ),
      ),
    );
  }
}

// =====================================================
// CLASS FEE STRUCTURE DIALOG
// =====================================================

class _FeeStructureDialog
    extends StatefulWidget {
  final String className;
  final double? currentFee;
  final double
      currentDiscountPercentage;

  const _FeeStructureDialog({
    required this.className,
    required this.currentFee,
    required this.currentDiscountPercentage,
  });

  @override
  State<_FeeStructureDialog>
      createState() =>
          _FeeStructureDialogState();
}

class _FeeStructureDialogState
    extends State<_FeeStructureDialog> {
  final formKey =
      GlobalKey<FormState>();

  late final TextEditingController
      feeController;

  late final TextEditingController
      discountController;

  @override
  void initState() {
    super.initState();

    feeController =
        TextEditingController(
      text:
          widget.currentFee == null
              ? ''
              : widget.currentFee!
                  .toStringAsFixed(
                    2,
                  ),
    );

    discountController =
        TextEditingController(
      text: widget
          .currentDiscountPercentage
          .toStringAsFixed(
        2,
      ),
    );
  }

  @override
  void dispose() {
    feeController.dispose();
    discountController.dispose();

    super.dispose();
  }

  double get fee =>
      double.tryParse(
        feeController.text.trim(),
      ) ??
      0;

  double get discountPercentage =>
      double.tryParse(
        discountController
            .text
            .trim(),
      ) ??
      0;

  double get discountAmount =>
      fee *
      discountPercentage /
      100;

  double get netFee =>
      fee -
      discountAmount;

  @override
  Widget build(
    BuildContext context,
  ) {
    return AlertDialog(
      title: const Text(
        'Class Fee Structure',
      ),
      content: SizedBox(
        width: 500,
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize:
                MainAxisSize.min,
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
              Text(
                'Class: '
                '${widget.className}',
                style:
                    const TextStyle(
                  fontWeight:
                      FontWeight.w600,
                  fontSize: 16,
                ),
              ),
              const SizedBox(
                height: 18,
              ),
              TextFormField(
                controller:
                    feeController,
                autofocus: true,
                keyboardType:
                    const TextInputType
                        .numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) {
                  setState(() {});
                },
                decoration:
                    const InputDecoration(
                  labelText:
                      'Monthly Fee *',
                  prefixIcon: Icon(
                    Icons
                        .payments_outlined,
                  ),
                ),
                validator: (value) {
                  final amount =
                      double.tryParse(
                    value?.trim() ??
                        '',
                  );

                  if (amount == null) {
                    return 'Enter a valid monthly fee';
                  }

                  if (amount < 0) {
                    return 'Fee cannot be negative';
                  }

                  return null;
                },
              ),
              const SizedBox(
                height: 14,
              ),
              TextFormField(
                controller:
                    discountController,
                keyboardType:
                    const TextInputType
                        .numberWithOptions(
                  decimal: true,
                ),
                onChanged: (_) {
                  setState(() {});
                },
                decoration:
                    const InputDecoration(
                  labelText:
                      'Default Discount (%)',
                  hintText:
                      'Example: 10',
                  prefixIcon: Icon(
                    Icons.percent_outlined,
                  ),
                  suffixText: '%',
                ),
                validator: (value) {
                  final amount =
                      double.tryParse(
                    value?.trim() ??
                        '',
                  );

                  if (amount == null) {
                    return 'Enter a valid percentage';
                  }

                  if (amount < 0 ||
                      amount > 100) {
                    return 'Discount must be between 0 and 100';
                  }

                  return null;
                },
              ),
              const SizedBox(
                height: 18,
              ),
              Container(
                width:
                    double.infinity,
                padding:
                    const EdgeInsets.all(
                  15,
                ),
                decoration:
                    BoxDecoration(
                  color:
                      const Color(
                    0xFFF5F7FB,
                  ),
                  borderRadius:
                      BorderRadius.circular(
                    10,
                  ),
                  border:
                      Border.all(
                    color:
                        const Color(
                      0xFFE5E7EB,
                    ),
                  ),
                ),
                child: Column(
                  children: [
                    _PreviewRow(
                      title:
                          'Monthly Fee',
                      value:
                          fee.toStringAsFixed(
                        2,
                      ),
                    ),
                    const SizedBox(
                      height: 8,
                    ),
                    _PreviewRow(
                      title:
                          'Discount',
                      value:
                          '${discountPercentage.toStringAsFixed(2)}%',
                    ),
                    const SizedBox(
                      height: 8,
                    ),
                    _PreviewRow(
                      title:
                          'Discount Amount',
                      value:
                          discountAmount
                              .toStringAsFixed(
                        2,
                      ),
                    ),
                    const Divider(
                      height: 22,
                    ),
                    _PreviewRow(
                      title:
                          'Net Monthly Fee',
                      value:
                          netFee.toStringAsFixed(
                        2,
                      ),
                      bold: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(
                height: 12,
              ),
              const Text(
                'The default percentage is '
                'applied automatically when '
                'new monthly fee records are '
                'generated. Individual students '
                'can still have a different discount.',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(
              context,
            );
          },
          child: const Text(
            'Cancel',
          ),
        ),
        FilledButton.icon(
          onPressed: () {
            if (!formKey
                .currentState!
                .validate()) {
              return;
            }

            Navigator.pop(
              context,
              _FeeStructureResult(
                monthlyFee: fee,
                discountPercentage:
                    discountPercentage,
              ),
            );
          },
          icon: const Icon(
            Icons.save_outlined,
          ),
          label: const Text(
            'Save Structure',
          ),
        ),
      ],
    );
  }
}

class _FeeStructureResult {
  final double monthlyFee;
  final double
      discountPercentage;

  const _FeeStructureResult({
    required this.monthlyFee,
    required this.discountPercentage,
  });
}

// =====================================================
// INDIVIDUAL STUDENT FEE DIALOG
// =====================================================

class _ChargeEditDialog
    extends StatefulWidget {
  final String studentName;
  final double monthlyFee;
  final double discountPercentage;
  final double otherCharges;
  final String notes;

  const _ChargeEditDialog({
    required this.studentName,
    required this.monthlyFee,
    required this.discountPercentage,
    required this.otherCharges,
    required this.notes,
  });

  @override
  State<_ChargeEditDialog>
      createState() =>
          _ChargeEditDialogState();
}

class _ChargeEditDialogState
    extends State<_ChargeEditDialog> {
  final formKey =
      GlobalKey<FormState>();

  late final TextEditingController
      discountController;

  late final TextEditingController
      otherController;

  late final TextEditingController
      notesController;

  @override
  void initState() {
    super.initState();

    discountController =
        TextEditingController(
      text: widget
          .discountPercentage
          .toStringAsFixed(
        2,
      ),
    );

    otherController =
        TextEditingController(
      text: widget
          .otherCharges
          .toStringAsFixed(
        2,
      ),
    );

    notesController =
        TextEditingController(
      text: widget.notes,
    );
  }

  @override
  void dispose() {
    discountController.dispose();
    otherController.dispose();
    notesController.dispose();

    super.dispose();
  }

  double get discountPercentage =>
      double.tryParse(
        discountController
            .text
            .trim(),
      ) ??
      0;

  double get otherCharges =>
      double.tryParse(
        otherController
            .text
            .trim(),
      ) ??
      0;

  double get discountAmount =>
      widget.monthlyFee *
      discountPercentage /
      100;

  double get netFee =>
      widget.monthlyFee -
      discountAmount +
      otherCharges;

  @override
  Widget build(
    BuildContext context,
  ) {
    return AlertDialog(
      title: const Text(
        'Individual Student Fee',
      ),
      content: SizedBox(
        width: 520,
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize:
                MainAxisSize.min,
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
              Text(
                widget.studentName,
                style:
                    const TextStyle(
                  fontSize: 17,
                  fontWeight:
                      FontWeight.w600,
                ),
              ),
              const SizedBox(
                height: 4,
              ),
              Text(
                'Monthly Fee: '
                '${widget.monthlyFee.toStringAsFixed(2)}',
                style:
                    const TextStyle(
                  color: Colors.grey,
                ),
              ),
              const SizedBox(
                height: 18,
              ),
              Row(
                children: [
                  Expanded(
                    child:
                        TextFormField(
                      controller:
                          discountController,
                      keyboardType:
                          const TextInputType
                              .numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) {
                        setState(() {});
                      },
                      decoration:
                          const InputDecoration(
                        labelText:
                            'Discount (%)',
                        prefixIcon:
                            Icon(
                          Icons
                              .percent_outlined,
                        ),
                        suffixText:
                            '%',
                      ),
                      validator:
                          (value) {
                        final amount =
                            double.tryParse(
                          value?.trim() ??
                              '',
                        );

                        if (amount ==
                            null) {
                          return 'Invalid percentage';
                        }

                        if (amount < 0 ||
                            amount >
                                100) {
                          return 'Use 0 to 100';
                        }

                        return null;
                      },
                    ),
                  ),
                  const SizedBox(
                    width: 12,
                  ),
                  Expanded(
                    child:
                        TextFormField(
                      controller:
                          otherController,
                      keyboardType:
                          const TextInputType
                              .numberWithOptions(
                        decimal: true,
                      ),
                      onChanged: (_) {
                        setState(() {});
                      },
                      decoration:
                          const InputDecoration(
                        labelText:
                            'Other Charges',
                        prefixIcon:
                            Icon(
                          Icons
                              .add_card_outlined,
                        ),
                      ),
                      validator:
                          (value) {
                        final amount =
                            double.tryParse(
                          value?.trim() ??
                              '',
                        );

                        if (amount ==
                            null) {
                          return 'Invalid amount';
                        }

                        if (amount <
                            0) {
                          return 'Cannot be negative';
                        }

                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(
                height: 16,
              ),
              Container(
                width:
                    double.infinity,
                padding:
                    const EdgeInsets.all(
                  14,
                ),
                decoration:
                    BoxDecoration(
                  color:
                      const Color(
                    0xFFF5F7FB,
                  ),
                  borderRadius:
                      BorderRadius.circular(
                    10,
                  ),
                ),
                child: Column(
                  children: [
                    _PreviewRow(
                      title:
                          'Discount Amount',
                      value:
                          discountAmount
                              .toStringAsFixed(
                        2,
                      ),
                    ),
                    const SizedBox(
                      height: 7,
                    ),
                    _PreviewRow(
                      title:
                          'Other Charges',
                      value:
                          otherCharges
                              .toStringAsFixed(
                        2,
                      ),
                    ),
                    const Divider(
                      height: 20,
                    ),
                    _PreviewRow(
                      title: 'Net Fee',
                      value:
                          netFee.toStringAsFixed(
                        2,
                      ),
                      bold: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(
                height: 14,
              ),
              TextField(
                controller:
                    notesController,
                maxLines: 3,
                decoration:
                    const InputDecoration(
                  labelText: 'Notes',
                  hintText:
                      'Example: Scholarship discount',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(
              context,
            );
          },
          child: const Text(
            'Cancel',
          ),
        ),
        FilledButton.icon(
          onPressed: () {
            if (!formKey
                .currentState!
                .validate()) {
              return;
            }

            Navigator.pop(
              context,
              _ChargeEditResult(
                discountPercentage:
                    discountPercentage,
                otherCharges:
                    otherCharges,
                notes:
                    notesController
                        .text
                        .trim(),
              ),
            );
          },
          icon: const Icon(
            Icons.save_outlined,
          ),
          label: const Text(
            'Save',
          ),
        ),
      ],
    );
  }
}

class _ChargeEditResult {
  final double
      discountPercentage;

  final double otherCharges;

  final String notes;

  const _ChargeEditResult({
    required this.discountPercentage,
    required this.otherCharges,
    required this.notes,
  });
}

// =====================================================
// PAYMENT DIALOG
// =====================================================

class _PaymentDialog
    extends StatefulWidget {
  final String studentName;
  final String feeMonth;
  final double balance;

  const _PaymentDialog({
    required this.studentName,
    required this.feeMonth,
    required this.balance,
  });

  @override
  State<_PaymentDialog>
      createState() =>
          _PaymentDialogState();
}

class _PaymentDialogState
    extends State<_PaymentDialog> {
  final formKey =
      GlobalKey<FormState>();

  late final TextEditingController
      amountController;

  final referenceController =
      TextEditingController();

  final notesController =
      TextEditingController();

  DateTime paymentDate =
      DateTime.now();

  String paymentMethod =
      'cash';

  @override
  void initState() {
    super.initState();

    amountController =
        TextEditingController(
      text: widget.balance
          .toStringAsFixed(
        2,
      ),
    );
  }

  @override
  void dispose() {
    amountController.dispose();
    referenceController.dispose();
    notesController.dispose();

    super.dispose();
  }

  Future<void> _pickDate() async {
    final result =
        await showDatePicker(
      context: context,
      initialDate:
          paymentDate,
      firstDate: DateTime(
        2020,
      ),
      lastDate: DateTime(
        2100,
      ),
    );

    if (result == null) {
      return;
    }

    setState(() {
      paymentDate = result;
    });
  }

  @override
  Widget build(
    BuildContext context,
  ) {
    return AlertDialog(
      title: const Text(
        'Receive Fee Payment',
      ),
      content: SizedBox(
        width: 520,
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize:
                MainAxisSize.min,
            crossAxisAlignment:
                CrossAxisAlignment.start,
            children: [
              Text(
                widget.studentName,
                style:
                    const TextStyle(
                  fontSize: 17,
                  fontWeight:
                      FontWeight.w600,
                ),
              ),
              const SizedBox(
                height: 4,
              ),
              Text(
                'Month: '
                '${widget.feeMonth}'
                '   •   Balance: '
                '${widget.balance.toStringAsFixed(2)}',
                style:
                    const TextStyle(
                  color: Colors.grey,
                ),
              ),
              const SizedBox(
                height: 18,
              ),
              TextFormField(
                controller:
                    amountController,
                autofocus: true,
                keyboardType:
                    const TextInputType
                        .numberWithOptions(
                  decimal: true,
                ),
                decoration:
                    const InputDecoration(
                  labelText:
                      'Payment Amount *',
                  prefixIcon:
                      Icon(
                    Icons
                        .payments_outlined,
                  ),
                ),
                validator: (value) {
                  final amount =
                      double.tryParse(
                    value?.trim() ??
                        '',
                  );

                  if (amount == null) {
                    return 'Enter a valid amount';
                  }

                  if (amount <= 0) {
                    return 'Amount must be greater than zero';
                  }

                  if (amount >
                      widget.balance +
                          0.005) {
                    return 'Amount cannot exceed remaining balance';
                  }

                  return null;
                },
              ),
              const SizedBox(
                height: 14,
              ),
              Row(
                children: [
                  Expanded(
                    child:
                        DropdownButtonFormField<
                            String>(
              isExpanded: true,
                      initialValue:
                          paymentMethod,
                      decoration:
                          const InputDecoration(
                        labelText:
                            'Payment Method',
                        prefixIcon:
                            Icon(
                          Icons
                              .account_balance_wallet_outlined,
                        ),
                      ),
                      items:
                          const [
                        DropdownMenuItem(
                          value:
                              'cash',
                          child:
                              Text(
                            'Cash',
                          ),
                        ),
                        DropdownMenuItem(
                          value:
                              'bank',
                          child:
                              Text(
                            'Bank',
                          ),
                        ),
                        DropdownMenuItem(
                          value:
                              'card',
                          child:
                              Text(
                            'Card',
                          ),
                        ),
                        DropdownMenuItem(
                          value:
                              'mobile',
                          child:
                              Text(
                            'Mobile Payment',
                          ),
                        ),
                      ],
                      onChanged:
                          (value) {
                        setState(
                          () {
                            paymentMethod =
                                value ??
                                    'cash';
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(
                    width: 12,
                  ),
                  Expanded(
                    child: InkWell(
                      onTap:
                          _pickDate,
                      borderRadius:
                          BorderRadius.circular(
                        10,
                      ),
                      child:
                          InputDecorator(
                        decoration:
                            const InputDecoration(
                          labelText:
                              'Payment Date',
                          prefixIcon:
                              Icon(
                            Icons
                                .calendar_month_outlined,
                          ),
                        ),
                        child: Text(
                          _dateText(
                            paymentDate,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(
                height: 14,
              ),
              TextField(
                controller:
                    referenceController,
                decoration:
                    const InputDecoration(
                  labelText:
                      'Reference No.',
                  hintText:
                      'Optional',
                  prefixIcon:
                      Icon(
                    Icons.tag_outlined,
                  ),
                ),
              ),
              const SizedBox(
                height: 14,
              ),
              TextField(
                controller:
                    notesController,
                maxLines: 2,
                decoration:
                    const InputDecoration(
                  labelText: 'Notes',
                  hintText:
                      'Optional',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.pop(
              context,
            );
          },
          child: const Text(
            'Cancel',
          ),
        ),
        FilledButton.icon(
          onPressed: () {
            if (!formKey
                .currentState!
                .validate()) {
              return;
            }

            Navigator.pop(
              context,
              _PaymentResult(
                amount:
                    double.parse(
                  amountController
                      .text
                      .trim(),
                ),
                paymentDate:
                    paymentDate,
                paymentMethod:
                    paymentMethod,
                referenceNo:
                    referenceController
                        .text
                        .trim(),
                notes:
                    notesController
                        .text
                        .trim(),
              ),
            );
          },
          icon: const Icon(
            Icons
                .check_circle_outline,
          ),
          label: const Text(
            'Receive Payment',
          ),
        ),
      ],
    );
  }

  String _dateText(
    DateTime date,
  ) {
    return '${date.year}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }
}

class _PaymentResult {
  final double amount;
  final DateTime paymentDate;
  final String paymentMethod;
  final String referenceNo;
  final String notes;

  const _PaymentResult({
    required this.amount,
    required this.paymentDate,
    required this.paymentMethod,
    required this.referenceNo,
    required this.notes,
  });
}

// =====================================================
// PREVIEW ROW
// =====================================================

class _PreviewRow
    extends StatelessWidget {
  final String title;
  final String value;
  final bool bold;

  const _PreviewRow({
    required this.title,
    required this.value,
    this.bold = false,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontWeight:
                  bold
                      ? FontWeight.w600
                      : FontWeight.normal,
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontWeight:
                bold
                    ? FontWeight.bold
                    : FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

// =====================================================
// FEE STATUS BADGE
// =====================================================

class _FeeStatusBadge
    extends StatelessWidget {
  final String status;

  const _FeeStatusBadge({
    required this.status,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    Color background;
    Color foreground;

    switch (
        status.toLowerCase()) {
      case 'paid':
        background =
            const Color(
          0xFFE8F5E9,
        );

        foreground =
            const Color(
          0xFF2E7D32,
        );

        break;

      case 'partial':
        background =
            const Color(
          0xFFFFF3E0,
        );

        foreground =
            const Color(
          0xFFEF6C00,
        );

        break;

      default:
        background =
            const Color(
          0xFFFFEBEE,
        );

        foreground =
            const Color(
          0xFFC62828,
        );
    }

    return Container(
      padding:
          const EdgeInsets.symmetric(
        horizontal: 10,
        vertical: 5,
      ),
      decoration:
          BoxDecoration(
        color: background,
        borderRadius:
            BorderRadius.circular(
          18,
        ),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: foreground,
          fontWeight:
              FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

// =====================================================
// SUMMARY CARD
// =====================================================

class _FeeSummaryCard
    extends StatelessWidget {
  final double width;
  final String title;
  final String value;
  final IconData icon;

  const _FeeSummaryCard({
    required this.width,
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(
    BuildContext context,
  ) {
    return SizedBox(
      width: width,
      child: Container(
        padding:
            const EdgeInsets.all(
          15,
        ),
        decoration:
            BoxDecoration(
          color: Colors.white,
          borderRadius:
              BorderRadius.circular(
            14,
          ),
          border: Border.all(
            color: const Color(
              0xFFE5E7EB,
            ),
          ),
        ),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor:
                  const Color(
                0xFFEEF2FF,
              ),
              child: Icon(
                icon,
                color:
                    const Color(
                  0xFF4F46E5,
                ),
              ),
            ),
            const SizedBox(
              width: 12,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style:
                        const TextStyle(
                      color:
                          Colors.grey,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(
                    height: 3,
                  ),
                  Text(
                    value,
                    maxLines: 1,
                    overflow:
                        TextOverflow.ellipsis,
                    style:
                        const TextStyle(
                      fontSize: 18,
                      fontWeight:
                          FontWeight.bold,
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
}

// =====================================================
// MONTH NAME
// =====================================================

String _monthName(
  int month,
) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  if (month < 1 ||
      month > 12) {
    return 'Month';
  }

  return months[
    month - 1
  ];
}