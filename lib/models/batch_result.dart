class BatchOperationResult {
  const BatchOperationResult({
    this.succeeded = 0,
    this.failed = 0,
    this.lastError,
  });

  final int succeeded;
  final int failed;
  final String? lastError;

  bool get hasFailures => failed > 0;
  int get total => succeeded + failed;

  String get summaryLine {
    if (failed == 0) return '成功 $succeeded 项';
    if (succeeded == 0) return '失败 $failed 项';
    return '成功 $succeeded 项，失败 $failed 项';
  }
}
