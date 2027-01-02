// ignore_for_file: deprecated_member_use

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get confirm => '确认';

  @override
  String get cancel => '取消';

  @override
  String get create => '创建';

  @override
  String get delete => '删除';

  @override
  String get clear => '清除';

  @override
  String get resume => '继续';

  @override
  String get practice => '练习';

  @override
  String get test => '测试';

  @override
  String get preview => '预览';

  @override
  String get add => '添加';

  @override
  String get reset => '重置';

  @override
  String get submit => '提交';

  @override
  String get previous => '上一题';

  @override
  String get next => '下一题';

  @override
  String get reload => '重新加载';

  @override
  String get retry => '重试';

  @override
  String get manage => '管理';

  @override
  String get system => '跟随系统';

  @override
  String get light => '浅色';

  @override
  String get dark => '深色';

  @override
  String get english => 'English';

  @override
  String get chinese => '中文';

  @override
  String get explanation => '解析';

  @override
  String get explanationColon => '解析：';

  @override
  String get correct => '正确';

  @override
  String get wrong => '错误';

  @override
  String get unanswered => '未作答';

  @override
  String get total => '总计';

  @override
  String get jumpToChapter => '跳转到章节';

  @override
  String chapterNumbers(String numbers) {
    return '第 $numbers 题';
  }

  @override
  String chapterQuestion(int number) {
    return '第 $number 题';
  }

  @override
  String chapterQuestionRange(int first, int last) {
    return '第 $first–$last 题';
  }

  @override
  String get sectionDisplayError => '此部分暂时无法显示。';

  @override
  String get navLibrary => '题库';

  @override
  String get navSettings => '设置';

  @override
  String get searchQuestionBanksHint => '搜索题库…';

  @override
  String get searchTooltip => '搜索';

  @override
  String get closeSearchTooltip => '关闭搜索';

  @override
  String get importPackageTooltip => '导入题库包';

  @override
  String get questionBanks => '题库';

  @override
  String questionOf(int current, int total) {
    return '第 $current / $total 题';
  }

  @override
  String answeredProgress(int total, int answered, int percent) {
    return '$total 道题 • 已学习 $answered 道（$percent%）';
  }

  @override
  String questionsChapters(int questions, int chapters) {
    return '$questions 道题 • $chapters 个章节';
  }

  @override
  String get quickActions => '快捷操作';

  @override
  String get importingPackage => '正在导入题库包';

  @override
  String get deleteQuestionBank => '删除题库';

  @override
  String get loadDemoBanks => '加载 7 个内置示例题库';

  @override
  String get importFromFile => '从文件导入（.ezp）';

  @override
  String get readyToPractice => '开始学习';

  @override
  String get readyToPracticeMessage =>
      '加载覆盖全部题型的 7 个内置示例题库即可立即体验，也可以导入自己的学习题库包。';

  @override
  String get readyToPracticePureMessage => '从设备导入 .ezp 题库包即可开始刷题学习。';

  @override
  String noResults(String query) {
    return '未找到“$query”';
  }

  @override
  String get tryDifferentSearch => '请尝试其他搜索关键词。';

  @override
  String importedSuccess(String name) {
    return '已成功导入“$name”';
  }

  @override
  String alreadyInLibrary(String name) {
    return '“$name”已在题库中';
  }

  @override
  String importFailed(String error) {
    return '导入失败：$error';
  }

  @override
  String demoLoaded(int count) {
    return '已成功加载 $count 个示例题库！';
  }

  @override
  String get selectingFile => '正在选择文件…';

  @override
  String get loadingDemoBanks => '正在加载示例题库…';

  @override
  String get viewDetailsChapters => '查看详情与章节';

  @override
  String get resumePractice => '继续练习';

  @override
  String get startPractice => '开始练习';

  @override
  String get previewQuestions => '预览题目';

  @override
  String get previewQuestionsSubtitle => '查看答案，不影响练习进度';

  @override
  String questionsChaptersInline(int questions, int chapters) {
    return '共 $questions 道题 • $chapters 个章节';
  }

  @override
  String get learningOverview => '全库与章节累计进度';

  @override
  String get answered => '已答';

  @override
  String get accuracy => '正确率';

  @override
  String get chaptersSections => '章节与分区';

  @override
  String get noChapters => '暂无章节。';

  @override
  String questionCount(int count) {
    return '$count 道题';
  }

  @override
  String get practiceAllChapter => '练习本章全部题目';

  @override
  String get clearStudyRecords => '清除学习记录';

  @override
  String get clearRecordsMessage =>
      '确定清除该题库的全部练习轮次、作答、草稿、测试历史与 AI 对话吗？收藏的题目会保留。此操作无法撤销。';

  @override
  String get clearRecords => '清除记录';

  @override
  String get confirmDeletion => '确认删除';

  @override
  String deleteQuestionBankMessage(String name) {
    return '将删除“$name”及其练习记录、收藏、AI 对话和未完成的测试。已提交的测试及相关资源会保留。此操作无法撤销。';
  }

  @override
  String answerLabel(String answer) {
    return '答案：$answer';
  }

  @override
  String get quiz => '练习';

  @override
  String get noQuestionsSection => '此分区暂无题目';

  @override
  String get noQuestionsMessage => '请尝试选择其他章节或模式。';

  @override
  String get chapters => '章节';

  @override
  String get overview => '总览';

  @override
  String get resetThisQuestion => '重置本题';

  @override
  String get showExplanationAnalysis => '显示解析与分析';

  @override
  String get aiTutor => 'AI 辅导';

  @override
  String get aiConsentTitle => '允许向第三方 AI 发送内容吗？';

  @override
  String aiConsentMessage(String provider, String origin) {
    return '$provider\n$origin\n\n为生成回复，该服务会收到你的消息、当前对话的历史记录、辅导指令、设置中勾选的题目内容，以及已有的作答和判分结果。每次请求都使用你的 API 密钥验证身份。数据处理遵循该服务商的隐私政策。\n\n授权在退出练习或试卷复盘页面后失效。你也可以随时点按锁形按钮撤回授权。';
  }

  @override
  String get aiConsentSend => '同意并发送';

  @override
  String get aiConsentRevoke => '撤回 AI 共享授权';

  @override
  String get aiConsentRevoked => '已撤回授权，下次发送前会再次询问。';

  @override
  String get aiConsentInvalidTarget => '请先在设置中检查 AI 服务地址。';

  @override
  String get aiConsentChanged => '共享设置已更改，本次未发送。请重试并确认接收方。';

  @override
  String get overviewProgress => '进度';

  @override
  String questionRange(int total) {
    return '请输入 1 到 $total 之间的题号';
  }

  @override
  String questionOverview(int total) {
    return '题目总览（$total）';
  }

  @override
  String correctCount(int count) {
    return '正确（$count）';
  }

  @override
  String wrongCount(int count) {
    return '错误（$count）';
  }

  @override
  String pendingCount(int count) {
    return '待作答（$count）';
  }

  @override
  String get answerBack => '答案 / 背面';

  @override
  String get questionFront => '题目 / 正面';

  @override
  String get tapToFlip => '点击翻面查看答案';

  @override
  String get tapToFlipBack => '点击翻回正面';

  @override
  String selectionCount(int count) {
    return '已选 $count 项';
  }

  @override
  String missedChoices(String keys) {
    return '漏选 $keys';
  }

  @override
  String wrongChoices(String keys) {
    return '错选 $keys';
  }

  @override
  String get nextWithoutChecking => '保留选择，下一题';

  @override
  String get practiceUpdateFailed => '保存更改失败，请重试。';

  @override
  String get singleChoice => '单选题';

  @override
  String get multiSelect => '多选题';

  @override
  String get choiceCorrect => '选对';

  @override
  String get choiceIncorrect => '错选';

  @override
  String get choiceMissed => '漏选';

  @override
  String get choiceAnswer => '正确答案';

  @override
  String get checkAnswer => '检查答案';

  @override
  String get typeAnswerHint => '在此输入答案…';

  @override
  String answerForBlankHint(int index) {
    return '第 $index 空答案…';
  }

  @override
  String blank(int index) {
    return '第 $index 空';
  }

  @override
  String get yourAnswer => '你的答案';

  @override
  String get noAnswer => '（未作答）';

  @override
  String correctAnswer(String expected) {
    return '正确答案：$expected';
  }

  @override
  String get askAboutQuestion => '针对本题提问…';

  @override
  String get newSession => '新建会话';

  @override
  String get deleteSessionMessage => '此会话中的所有消息将被永久删除。';

  @override
  String get deleteCurrentSession => '删除当前会话';

  @override
  String session(int index) {
    return '会话 $index';
  }

  @override
  String get questionExplanation => '题目解析';

  @override
  String chat(int index) {
    return '对话 $index';
  }

  @override
  String aiError(String error) {
    return '错误：$error';
  }

  @override
  String stoppedSuffix(String text) {
    return '$text（已停止）';
  }

  @override
  String get submitAnswers => '提交答案';

  @override
  String get testResults => '测试结果';

  @override
  String get notEnoughQuestions => '题目不足，无法生成测试';

  @override
  String get submitTest => '提交测试';

  @override
  String submitTestMessage(int answered, int total) {
    return '确定提交测试吗？你已作答 $answered / $total 题。';
  }

  @override
  String get answerSaveFailed => '答案保存失败，请重试。';

  @override
  String get resultsSaveFailed => '测试结果保存失败，请重试。';

  @override
  String questionAnsweredCount(int count) {
    return '已答 $count 题';
  }

  @override
  String get excellentWork => '表现优秀！';

  @override
  String get passed => '已通过！';

  @override
  String get needsMorePractice => '需要更多练习';

  @override
  String timeSpent(String time) {
    return '用时：$time';
  }

  @override
  String get questionReview => '题目回顾';

  @override
  String notAnsweredAnswer(String answer) {
    return '未作答 • 答案：$answer';
  }

  @override
  String yourAnswerCorrect(String your, String correct) {
    return '你的答案：$your • 正确答案：$correct';
  }

  @override
  String get testTitle => '测试';

  @override
  String get settings => '设置';

  @override
  String get preferences => '偏好设置';

  @override
  String get appearance => '外观';

  @override
  String get practiceFeedback => '练习与反馈';

  @override
  String get dataStorage => '数据与存储';

  @override
  String get privacyTitle => '隐私与数据';

  @override
  String get privacyDeviceTitle => '本机存储';

  @override
  String get privacyDeviceBody =>
      'GotIt 在本机保存题库、练习轮次、草稿、作答、收藏、测试和 AI 对话。显示题目或对话中的网络图片时，应用可能会访问图片所在的网站。';

  @override
  String get privacyBackupTitle => '备份文件';

  @override
  String get privacyBackupBody =>
      '单库备份和全库备份都包含学习记录、本地图片和 AI 对话。GotIt 不会加密备份文件，请妥善保管。应用设置和已保存的 API 密钥不包含在备份中。';

  @override
  String get privacyAiTitle => '与 AI 辅导共享数据';

  @override
  String privacyAiProvider(String provider) {
    return '当前服务商为 $provider。进入练习或试卷复盘后，首次发送消息前请核对服务地址并确认共享。退出页面后授权失效，也可点按锁形按钮提前撤回。';
  }

  @override
  String get privacyAiBody =>
      '服务商会收到你的消息、当前对话的历史记录、辅导指令、在 AI 辅导设置中勾选的题目内容，以及已有的作答和判分结果。数据处理遵循该服务商的隐私政策。';

  @override
  String get privacyKeysTitle => 'API 密钥';

  @override
  String get privacyKeysBody =>
      'GotIt 将各服务商的密钥保存在设备的安全存储中。发送消息和测试连接时，应用会用密钥向配置的服务验证身份。如需删除密钥，请在“设置 → AI 辅导”中选择对应服务商，清空“API 密钥”输入框。';

  @override
  String get privacyDiagnosticsTitle => '诊断日志';

  @override
  String get privacyDiagnosticsBody =>
      'GotIt 在本机日志中记录错误详情、调用堆栈、应用版本和系统平台。你可以在“设置 → 数据与存储”中导出日志。';

  @override
  String get privacyDiagnosticsLocal => 'GotIt 将日志保存在本机，不会自动上传崩溃报告。是否分享日志由你决定。';

  @override
  String get privacyDiagnosticsRemote =>
      '本版本还可能自动向 Sentry 发送崩溃报告，帮助排查错误。报告不附带屏幕截图。';

  @override
  String get privacyDeletionTitle => '删除记录';

  @override
  String get privacyDeletionBody =>
      '删除题库后，已提交的测试会保留，可在“测试记录”中单独删除。要清除所有题库、学习记录和对话，请前往“设置 → 数据与存储 → 重置全部数据”。';

  @override
  String get privacyDeletionLimits =>
      '重置后，应用偏好、API 密钥、诊断日志、已导出的文件以及 AI 服务商持有的副本仍会保留。';

  @override
  String get data => '数据';

  @override
  String versionLabel(String version) {
    return 'GotIt · 版本 $version';
  }

  @override
  String versionLabelDev(String version) {
    return 'GotIt Dev · 版本 $version';
  }

  @override
  String get craftedFor => '为专注、刻意与愉悦的学习而打造';

  @override
  String bankCount(int count) {
    return '$count 个题库';
  }

  @override
  String testQuestionCountQs(int count) {
    return '$count 题';
  }

  @override
  String get theme => '主题';

  @override
  String get themeDescription => '可选择浅色、深色，或自动跟随系统外观。';

  @override
  String get language => '语言';

  @override
  String get languageDescription => '选择导航、控件与提示的显示语言。';

  @override
  String get studyQuizExperience => '学习与答题体验';

  @override
  String get studyQuizDescription =>
      '答对后自动前进。多选题或已显示解析时停留在当前题，滚动也会暂停翻题。连续答对时提示音逐步升高。';

  @override
  String get autoAdvance => '自动前进';

  @override
  String get showExplanations => '显示解析';

  @override
  String get progressBar => '进度条';

  @override
  String get soundEffects => '音效';

  @override
  String get ascendingPitch => '连对升调';

  @override
  String get hapticOff => '关闭';

  @override
  String get hapticGentle => '轻柔';

  @override
  String get hapticStandard => '标准';

  @override
  String get hapticGentleHint => '仅在判题时轻触一次';

  @override
  String get hapticStandardHint => '选择、判题和连对时提供触感';

  @override
  String get hapticFeedback => '触感反馈';

  @override
  String get confettiCelebration => '彩带庆祝';

  @override
  String get testQuestionCount => '测试题目数量';

  @override
  String get customModel => '自定义模型…';

  @override
  String get customModelHint => '输入模型 ID（例如 deepseek-flash、gpt-6-luna）';

  @override
  String get customBaseUrl => '自定义 Base URL';

  @override
  String get apiKey => 'API 密钥';

  @override
  String get apiKeyHint => '输入服务商 API 密钥';

  @override
  String get systemPersona => '系统人设';

  @override
  String get systemPersonaDescription => '定义 AI 辅导的教学语气、讲解风格与推理深度。';

  @override
  String get systemPersonaHint => '指导辅导语气与讲解深度的指令…';

  @override
  String get tutorPromptContext => '辅导提示上下文';

  @override
  String get tutorPromptContextDescription => '指定向 AI 辅导提问时注入提示上下文的问题内容。';

  @override
  String get questionStem => '题干';

  @override
  String get answerChoices => '选项';

  @override
  String get correctAnswerLabel => '正确答案';

  @override
  String get officialExplanation => '官方解析';

  @override
  String get testAiGateway => '测试 AI 网关连接';

  @override
  String get testingConnection => '正在测试连接…';

  @override
  String connectedIn(String latency) {
    return '连接成功，耗时 $latency';
  }

  @override
  String get systemPromptRestored => '系统提示词已恢复默认。';

  @override
  String get effortLow => '低';

  @override
  String get effortMedium => '中';

  @override
  String get effortHigh => '高';

  @override
  String get aiConnection => '连接';

  @override
  String get aiConnectionDescription =>
      'API 密钥保存在平台安全存储（Android KeyStore / iOS Keychain）中，不会写入偏好设置或备份。';

  @override
  String get aiProviderLabel => '服务商';

  @override
  String get aiProtocolLabel => '协议';

  @override
  String get aiModelLabel => '模型';

  @override
  String get aiModelReasoning => '模型与推理';

  @override
  String get aiModelReasoningDescription =>
      '“自动”由模型自行决定推理深度。推理模型始终会推理，级别只用于限制推理量；级别越高，响应越慢，消耗的 Token 越多。';

  @override
  String get sampleDataQa => '示例数据与质量验证';

  @override
  String get sampleDataDescription => '导入 7 个经过验证的题库，覆盖单选、判断、填空、完形、闪卡与阅读理解。';

  @override
  String get builtInDemoBanks => '内置示例题库';

  @override
  String get backupRestore => '备份与恢复';

  @override
  String get backupDescription =>
      '在此导出全部题库，或从单个题库的更多菜单导出题库与进度。两种 .gotitbackup 文件都可以在此恢复。备份包含个人作答和 AI 对话。';

  @override
  String get exportBackup => '导出全部题库备份';

  @override
  String get restoreBackup => '从备份恢复';

  @override
  String get storageMetrics => '存储统计';

  @override
  String get storageMetricsDescription => '本地 SQLite 数据库（quiz.db）中的实体数量。';

  @override
  String get dataManagement => '数据管理';

  @override
  String get dataManagementDescription => '永久清除所有已导入题库、学习会话与答题记录。此操作无法撤销。';

  @override
  String get clearAllDatabaseData => '清除全部数据库数据';

  @override
  String get resetAllData => '重置全部数据';

  @override
  String get resetAllDataMessage => '这将永久清除所有题库、学习会话、答题记录与收藏的题目。此操作无法撤销。';

  @override
  String get allDataReset => '全部数据库记录已重置。';

  @override
  String backupCreated(int banks, int questions) {
    return '备份已创建：$banks 个题库，$questions 道题。';
  }

  @override
  String backupFailed(String error) {
    return '备份失败：$error';
  }

  @override
  String get selectBackup => '选择 GotIt 备份';

  @override
  String get restoreLibraryBackup => '恢复题库备份';

  @override
  String get restoreMessage =>
      '这将用备份内容替换全部题库、答题记录、收藏题目与 AI 对话。恢复完成前，当前数据仅作为回滚文件保留；完成后无法撤销。';

  @override
  String get restoreBackupConfirm => '恢复备份';

  @override
  String get validatingBackup => '正在校验备份…';

  @override
  String get restoreComplete => '恢复完成';

  @override
  String restoredSummary(int banks, int questions) {
    return '已恢复 $banks 个题库与 $questions 道题。应用将重新加载恢复后的题库。';
  }

  @override
  String restoreFailed(String error) {
    return '恢复失败：$error';
  }

  @override
  String get preparingBackup => '正在准备备份…';

  @override
  String get preparingDemo => '正在准备内置示例题库…';

  @override
  String get banks => '题库';

  @override
  String get questions => '题目';

  @override
  String get sessions => '会话';

  @override
  String get records => '记录';

  @override
  String get startupTitle => 'GotIt 无法安全启动';

  @override
  String get startupMessage => '暂时无法打开题库或安全存储。请保留应用和本地数据，稍后重试。';

  @override
  String get startupStorageFull => '设备空间不足。请清理其他文件后重试，切勿卸载 GotIt 或清除应用数据。';

  @override
  String get startupUpdateRequired =>
      '题库由更新版本的 GotIt 保存。请直接更新应用后再打开，切勿先卸载或清除应用数据。';

  @override
  String get startupRecoveryRequired =>
      '无法确认本地题库是否完整，已暂停启动。请勿卸载应用或清除数据。请保留备份，联系 me@hihusky.com 获取帮助。邮件中请勿附上备份或密钥。';

  @override
  String get creatingSnapshot => '正在创建数据库快照…';

  @override
  String get hashingSnapshot => '正在计算数据库快照校验值…';

  @override
  String get packingArchive => '正在打包归档…';

  @override
  String get packingAssets => '正在打包资源…';

  @override
  String get backupComplete => '备份完成。';

  @override
  String get readingArchive => '正在读取备份归档…';

  @override
  String get validatingDatabase => '正在校验数据库…';

  @override
  String get installingBackup => '正在安装备份…';

  @override
  String backupShareText(int banks, int questions) {
    return 'GotIt 题库备份（$banks 个题库，$questions 道题）';
  }

  @override
  String get importDemoBanks => '导入 7 个内置示例题库';

  @override
  String get readingPackage => '正在读取题库包…';

  @override
  String get verifyingPackage => '正在校验并解析题库包…';

  @override
  String get savingQuestions => '正在保存题目…';

  @override
  String get importComplete => '导入完成。';

  @override
  String get loadFailed => '内容加载失败。';

  @override
  String get tryAgain => '重试';

  @override
  String get aiKeyMissing => '尚未配置 AI API 密钥。请在“设置 → AI 辅导”中添加。';

  @override
  String get aiTimeout => 'AI 服务响应超时。推理模型可能需要较长时间才开始输出，请重试或选择更低的推理级别。';

  @override
  String get exportDiagnostics => '导出诊断日志';

  @override
  String get diagnosticsUnavailable => '暂无本地诊断日志。';

  @override
  String get diagnosticsExport => 'GotIt 诊断日志';

  @override
  String get continueWithoutAi => '不使用 AI 继续';

  @override
  String get secureStorageUnavailable => '安全存储不可用，API 密钥未保存。';

  @override
  String get navTest => '测试';

  @override
  String get star => '收藏';

  @override
  String get unstar => '取消收藏';

  @override
  String get reviewMistakes => '错题';

  @override
  String get reviewStarred => '收藏';

  @override
  String starredCount(int count) {
    return '已收藏（$count）';
  }

  @override
  String get newTest => '新建测试';

  @override
  String get questionBank => '题库';

  @override
  String get testScope => '范围';

  @override
  String get wholeBook => '整个题库';

  @override
  String get startTest => '开始测试';

  @override
  String get questionMap => '题目导航';

  @override
  String get testHistory => '测试记录';

  @override
  String get noTestsYet => '暂无测试记录';

  @override
  String get noTestsYetMessage => '在上方配置并开始一次模拟测试。';

  @override
  String get noBanksForTest => '暂无题库';

  @override
  String get noBanksForTestMessage => '请先在题库页导入题库后再开始测试。';

  @override
  String get archivedQuestionUnavailable => '原题已丢失，无法恢复。';

  @override
  String get deleteTestRecord => '删除测试记录？';

  @override
  String get deleteTestRecordMessage => '该次测试记录将被永久删除。';

  @override
  String get done => '完成';

  @override
  String get practiceTestMistakes => '练习本次错题';

  @override
  String get relativeJustNow => '刚刚';

  @override
  String relativeMinutes(int count) {
    return '$count 分钟前';
  }

  @override
  String relativeHours(int count) {
    return '$count 小时前';
  }

  @override
  String relativeDays(int count) {
    return '$count 天前';
  }

  @override
  String chapterCount(int count) {
    return '$count 章';
  }

  @override
  String answeredAccuracy(int answered, int total, int accuracy) {
    return '已答 $answered/$total · 正确率 $accuracy%';
  }

  @override
  String get notStarted => '尚未开始';

  @override
  String get continuePractice => '继续练习';

  @override
  String testHistorySummary(int correct, int total, String time) {
    return '答对 $correct/$total · 用时 $time';
  }

  @override
  String get aiTutorEmptyTitle => '关于这道题，想了解什么？';

  @override
  String get aiQuickPrompts => '快捷提问';

  @override
  String get aiQuickPromptsHelp => '拖动调整顺序，点按编辑。首个可用的提问会优先显示。部分提问仅在特定题型或作答后显示。';

  @override
  String get aiQuickPromptAdd => '添加提问';

  @override
  String get aiQuickPromptEdit => '编辑提问';

  @override
  String get aiQuickPromptLabel => '按钮名称';

  @override
  String get aiQuickPromptMessage => '发送内容';

  @override
  String get aiQuickPromptSave => '保存';

  @override
  String get aiQuickPromptResetTitle => '恢复默认快捷提问？';

  @override
  String get aiQuickPromptResetMessage => '将恢复默认提问和顺序，移除所有修改和自定义提问。';

  @override
  String get aiQuickPromptDeleteMessage => '此操作将从 AI 辅导中移除这条自定义提问。';

  @override
  String aiQuickPromptResponseHint(String token) {
    return '用 $token 插入你已提交的答案。';
  }

  @override
  String get aiActionHint => '给点提示';

  @override
  String get aiActionSimpler => '更简单的解法';

  @override
  String get aiActionMistake => '分析错因';

  @override
  String get aiActionMissed => '分析漏选';

  @override
  String get aiActionEvidence => '定位原文';

  @override
  String get aiActionExplain => '讲解题目';

  @override
  String get aiActionWhyAnswer => '答案依据';

  @override
  String get aiActionWrongOptions => '分析其他选项';

  @override
  String get aiActionSteps => '分步解题';

  @override
  String get aiActionConcept => '核心考点';

  @override
  String get aiPromptExplain => '讲解这道题';

  @override
  String get aiPromptWhyAnswer => '为什么是这个答案？';

  @override
  String get aiPromptWrongOptions => '其他选项错在哪里？';

  @override
  String get aiPromptStepByStep => '一步步带我解题';

  @override
  String get aiPromptKeyConcept => '这道题考查什么知识点？';

  @override
  String get aiJumpToLatest => '回到最新';

  @override
  String get close => '关闭';

  @override
  String get send => '发送';

  @override
  String get stopGenerating => '停止生成';

  @override
  String get reasoning => '推理';

  @override
  String get reasoningAuto => '自动';

  @override
  String get aiConnecting => '连接中…';

  @override
  String get aiReasoningInProgress => '推理中…';

  @override
  String get aiWriting => '正在撰写…';

  @override
  String get aiRetry => '重试';

  @override
  String get aiEmptyResponse => '模型结束时没有给出回答。请重试，或换一个模型或推理级别。';

  @override
  String aiRequestFailedDetail(String detail) {
    return 'AI 请求失败：$detail';
  }

  @override
  String get aiSetUpMessage => '连接 AI 服务商，获取这道题的提示和分步讲解。';

  @override
  String get aiOpenSettings => '添加 API 密钥';

  @override
  String get activeTests => '未完成的测试';

  @override
  String get resumeTest => '继续测试';

  @override
  String get discardTest => '放弃测试';

  @override
  String get discardTestMessage => '这将永久删除本次未完成的试卷和作答记录。';

  @override
  String get discardTestFailed => '无法放弃测试，请重试。';

  @override
  String get testAlreadyActive => '该范围已有未完成的测试。请先完成或放弃上方的测试。';

  @override
  String get pauseTestTitle => '保存并退出测试？';

  @override
  String get pauseTestMessage => '退出后将暂停计时。可在“测试”页继续本次测试。';

  @override
  String get saveAndExitTest => '保存并退出';

  @override
  String testDraftProgress(int answered, int total, String time) {
    return '已答 $answered/$total 题 · $time';
  }

  @override
  String get studied => '已学习';

  @override
  String get viewed => '已看闪卡';

  @override
  String get viewedCard => '已看';

  @override
  String viewedCount(int count) {
    return '已看（$count）';
  }

  @override
  String studiedProgress(int studied, int total) {
    return '已学习 $studied/$total';
  }

  @override
  String gradedAccuracy(int correct, int graded, int accuracy) {
    return '答对 $correct/$graded（正确率 $accuracy%）';
  }

  @override
  String get practiceComplete => '本组练习已完成';

  @override
  String roundStudied(int count) {
    return '本轮学习 $count 题';
  }

  @override
  String retryRoundMistakes(int count) {
    return '再练本轮错题（$count）';
  }

  @override
  String get finishPractice => '结束练习';

  @override
  String get summary => '总结';

  @override
  String get homeHelpTitle => '如何获取题库？';

  @override
  String get homeHelpBody =>
      '向老师或题库作者索取 .ezp 文件，保存到设备的“文件”或“下载”目录，再选择“从文件导入”。\n\n如需自行制作，可在电脑上把 data.json 和配图放入同一文件夹，在 GotIt 项目中运行 dart run ezp pack my-bank/ -o my-bank.ezp，把 my-bank 换成你的文件夹名。\n\n已有 .gotitbackup 文件？选择“从备份恢复”即可找回题库和学习记录。';

  @override
  String get packageTypeError => '请选择 .ezp 题库包。如果是 .gotitbackup 文件，请使用“从备份恢复”。';

  @override
  String get packageSizeError => '文件过大，请联系作者拆分题库。';

  @override
  String get packageReadError => '请确认文件已下载到本机且可读取，然后重试。';

  @override
  String get packageArchiveError => '无法打开题库包。请重新下载，或联系作者用 ezp 校验。';

  @override
  String packageAnswerError(String field) {
    return '请检查 $field 的答案是否完整、有效，再重新打包。';
  }

  @override
  String packageFieldError(String field) {
    return '请检查 data.json 中的 $field，校验后重新打包。';
  }

  @override
  String get packageEmptyError => '请添加可作答的题目后重新打包。';

  @override
  String get libraryWriteError => '无法更新题库，请检查设备可用空间后重试。';

  @override
  String get libraryCleanupError => '已清空记录，部分图片未能删除。重启应用后将再次尝试清理。';

  @override
  String get backupShared => '备份已交给所选应用。删除数据前，请确认备份已保存。';

  @override
  String get backupDismissed => '已取消分享，备份仅保存在临时目录。';

  @override
  String get backupUnconfirmed => '无法确认分享结果。删除数据前，请先检查保存位置。';

  @override
  String get backupInvalid => '请选择完整、未损坏的 .gotitbackup 文件。';

  @override
  String get exportMissingAssets => '题库或历史试卷中有图片缺失或损坏。请保留本机数据，使用含完整图片的备份恢复后再试。';

  @override
  String get restoreMissingAssets => '备份中有图片缺失或损坏。请改用其他完整备份。本机数据未被替换。';

  @override
  String get backupInconsistentLibrary =>
      '学习记录或题库内容不完整。请保留本机数据和已有备份，联系支持人员协助恢复。';

  @override
  String get backupUnsupported => '不支持此备份版本。请更新 GotIt 或选择其他备份。';

  @override
  String get backupSizeError => '备份超出文件大小或数量限制。';

  @override
  String get backupRecoveryRequired => '请重启 GotIt 恢复题库。完成恢复前，请保留备份文件。';

  @override
  String get backupStorageError => '请检查文件访问权限和可用空间，然后重试。';

  @override
  String get cancellingOperation => '正在取消…';

  @override
  String get aiPromptHint => '给我一点提示，先别告诉我答案。';

  @override
  String get aiPromptSimpler => '我答对了，有没有更简单的解法？';

  @override
  String aiPromptMistake(String response) {
    return '我的答案是“$response”，请分析我错在哪里。';
  }

  @override
  String aiPromptMissed(String response) {
    return '我选了 $response，请解释我漏选的选项。';
  }

  @override
  String get aiPromptEvidence => '请帮我定位原文依据。';

  @override
  String get aiRequestFailed => 'AI 请求失败。请检查连接后重试。';

  @override
  String get practiceSearchHint => '搜题或输入题号';

  @override
  String get searchQuestionsHint => '搜索题目…';

  @override
  String get searchQuestionsEmpty => '搜索题干、选项或解析。';

  @override
  String get searchScopeStem => '题干';

  @override
  String get searchScopeChoices => '选项';

  @override
  String get searchScopeExplanation => '解析';

  @override
  String searchMatchedIn(String fields) {
    return '匹配于$fields';
  }

  @override
  String get searchAlsoIncludeExplanation => '同时搜索解析';

  @override
  String searchResultsTruncated(int count) {
    return '$count+ 题';
  }

  @override
  String get searchQuestionPreview => '题目预览';

  @override
  String get searchBackToResults => '返回搜索结果';

  @override
  String get searchShowAnswer => '查看答案';

  @override
  String get searchHideAnswer => '隐藏答案';

  @override
  String searchJumpToQuestionNumber(int number) {
    return '跳转到第 $number 题';
  }

  @override
  String get searchCurrentQuestion => '当前题目';

  @override
  String get searchOutsideCurrentSet => '不在当前练习范围';

  @override
  String get moreOptionsTooltip => '更多选项';

  @override
  String practiceMatchingQuestions(int count) {
    return '练习匹配题目（$count）';
  }

  @override
  String get viewFullImage => '查看大图';

  @override
  String roundNumber(int number) {
    return '第 $number 轮';
  }

  @override
  String get savedAnswer => '历史作答';

  @override
  String startRoundNumber(int number) {
    return '开始第 $number 轮';
  }

  @override
  String get exportBank => '导出题库与进度';

  @override
  String get exportBankAction => '导出';

  @override
  String exportBankMessage(String name) {
    return '将“$name”及其图片、练习轮次、草稿、收藏、测试和 AI 对话保存为 .gotitbackup 文件。请妥善保管。换设备后，在「设置 → 数据与存储 → 从备份恢复」中选择此文件。';
  }

  @override
  String get bankBackupShare => 'GotIt 单题库与学习进度备份';

  @override
  String get bankBackupCreated => '已导出题库与学习进度。';

  @override
  String get restoreBankTitle => '恢复单个题库';

  @override
  String restoreBankMessage(String name) {
    return '将“$name”及其学习进度加入本机？现有题库会保留。';
  }

  @override
  String get replaceBankTitle => '替换这个题库？';

  @override
  String replaceBankMessage(String name) {
    return '本机已有“$name”。恢复将覆盖该题库的进度、草稿、收藏、测试和 AI 对话，无法撤销。其他题库不受影响。';
  }

  @override
  String get replaceBankConfirm => '确认替换此题库';

  @override
  String get bankRestored => '已恢复该题库与学习进度，其他题库保持不变。';

  @override
  String get roundSelected => '指定题目';

  @override
  String get roundRetry => '错题重练';

  @override
  String get roundHistory => '历史';

  @override
  String get roundActive => '进行中';

  @override
  String get roundNew => '开启新一轮';

  @override
  String get roundContinue => '继续';

  @override
  String get roundEnded => '已结束';

  @override
  String get roundCompleted => '已完成';

  @override
  String get roundEnd => '结束本轮';

  @override
  String get roundRepeat => '重练原题';

  @override
  String get roundLatest => '最近练习';

  @override
  String get roundOthers => '其他轮次';

  @override
  String get roundAllMistakes => '查看全部历史错题';

  @override
  String get roundNoHistory => '已完成或提前结束的轮次会显示在这里。';

  @override
  String get roundEndMessage => '本轮会移至历史，已提交的作答和成绩会保留。结束后无法继续本轮。';

  @override
  String roundReplaceMessage(String name) {
    return '“$name”将移至历史，保留已提交的作答和成绩。新一轮进度从零开始。';
  }

  @override
  String get roundNewAll => '开启全库新一轮';

  @override
  String roundCompare(String name) {
    return '与“$name”对比';
  }

  @override
  String get roundBothCorrect => '两次都对';

  @override
  String get roundRecovered => '由错转对';

  @override
  String get roundRegressed => '由对转错';

  @override
  String get roundBothWrong => '两次都错';

  @override
  String get roundPrevious => '累计练习';

  @override
  String get roundFailed => '轮次更新失败，请重试。';

  @override
  String get roundReview => '回看作答';

  @override
  String get roundOptions => '轮次操作';

  @override
  String get roundPreview => '预览本轮';

  @override
  String roundNewMessage(String name) {
    return '为“$name”开启新一轮？以往的作答、成绩和收藏都会保留。';
  }

  @override
  String get homeRoundStart => '开始';

  @override
  String homePending(int count) {
    return '待订正 $count';
  }

  @override
  String homeStarred(int count) {
    return '已收藏 $count';
  }

  @override
  String roundCompletedCount(int count, int total) {
    return '已完成 $count / $total';
  }

  @override
  String roundAccuracy(int accuracy) {
    return '正确率 $accuracy%';
  }

  @override
  String roundPreviewScope(String scope) {
    return '预览$scope';
  }

  @override
  String get practicePreviewNote => '预览 · 不计入练习进度';

  @override
  String get practiceThisAnswer => '本次作答';

  @override
  String get practiceLastAnswer => '上次作答';

  @override
  String get practiceNoAttempts => '暂无作答记录';

  @override
  String get practiceAnswers => '作答历史';

  @override
  String get practiceDraftFailed => '草稿保存失败，请在离开前检查作答。';

  @override
  String practiceChanges(int corrected, int regressed) {
    return '已订正 $corrected 题 · 新答错 $regressed 题';
  }

  @override
  String practiceScoreChange(int before, int after) {
    return '同一组题的正确率 · $before% → $after%';
  }

  @override
  String get roundSearchSource => '搜索结果';

  @override
  String get roundTestSource => '测试错题';
}
