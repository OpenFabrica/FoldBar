import Foundation

enum AppLanguage: String, Codable, CaseIterable, Identifiable {
    case system
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case en
    case ja

    var id: Self { self }

    var menuTitle: String {
        switch self {
        case .system: return L("跟随系统")
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .en: return "English"
        case .ja: return "日本語"
        }
    }
}

enum ResolvedLanguage: String {
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case en
    case ja
}

enum L10n {
    private static let lock = NSLock()
    private static var stored: AppLanguage = .system

    static var language: AppLanguage {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }

    static var resolved: ResolvedLanguage {
        switch language {
        case .zhHans: return .zhHans
        case .zhHant: return .zhHant
        case .en: return .en
        case .ja: return .ja
        case .system:
            for code in Locale.preferredLanguages {
                let lower = code.lowercased()
                if lower.hasPrefix("zh-hant") || lower.hasPrefix("zh-tw") || lower.hasPrefix("zh-hk") || lower.hasPrefix("zh-mo") {
                    return .zhHant
                }
                if lower.hasPrefix("zh") { return .zhHans }
                if lower.hasPrefix("ja") { return .ja }
                if lower.hasPrefix("en") { return .en }
            }
            return .en
        }
    }

    static func text(_ key: String) -> String {
        let lang = resolved
        if lang == .zhHans { return key }
        guard let entry = table[key] else { return key }
        switch lang {
        case .zhHans: return key
        case .en: return entry.0
        case .zhHant: return entry.1
        case .ja: return entry.2
        }
    }

    static func format(_ key: String, _ args: CVarArg...) -> String {
        String(format: text(key), arguments: args)
    }

    /// Maps Simplified Chinese keys to (English, Traditional Chinese, Japanese).
    private static let table: [String: (String, String, String)] = [
        // App & General
        "折栏": ("FoldBar", "折欄", "FoldBar"),
        "折栏设置": ("FoldBar Settings", "折欄設定", "FoldBar 設定"),
        "折栏设置…": ("FoldBar Settings…", "折欄設定…", "FoldBar 設定…"),
        "欢迎使用折栏": ("Welcome to FoldBar", "歡迎使用折欄", "FoldBar へようこそ"),
        "折栏 · 已展开": ("FoldBar · Expanded", "折欄 · 已展開", "FoldBar · 展開中"),
        "折栏展开项目": ("FoldBar Expanded Items", "折欄展開項目", "FoldBar 展開項目"),
        "折栏 Pro": ("FoldBar Pro", "折欄 Pro", "FoldBar Pro"),
        "退出": ("Quit", "結束", "終了"),
        "退出应用": ("Quit App", "結束應用程式", "アプリを終了"),
        "返回总览": ("Back to Overview", "返回總覽", "概要に戻る"),
        "跟随系统": ("Follow System", "跟隨系統", "システムに従う"),
        "系统": ("System", "系統", "システム"),
        "浅色": ("Light", "淺色", "ライト"),
        "深色": ("Dark", "深色", "ダーク"),
        "语言": ("Language", "語言", "言語"),

        // Slots & Metrics
        "外环": ("Ring", "外環", "リング"),
        "中心": ("Center", "中心", "センター"),
        "底条": ("Bar", "底條", "バー"),
        "CPU": ("CPU Usage", "CPU", "CPU 使用率"),
        "内存": ("Memory", "記憶體", "メモリ"),
        "电池": ("Battery", "電池", "バッテリー"),
        "Wi-Fi": ("Wi-Fi", "Wi-Fi", "Wi-Fi"),
        "磁盘": ("Disk", "磁碟", "ディスク"),
        "音量": ("Volume", "音量", "音量"),
        "蓝牙": ("Bluetooth", "藍牙", "Bluetooth"),
        "显示器": ("Display", "顯示器", "ディスプレイ"),
        "网络活动": ("Network Activity", "網路活動", "ネットワーク"),

        // Starter Profiles
        "日常": ("Everyday", "日常", "日常"),
        "工作": ("Work", "工作", "仕事"),
        "专注": ("Focus", "專注", "集中"),

        // Enums
        "无动作": ("Do Nothing", "無動作", "何もしない"),
        "打开总览": ("Show Popover", "開啟總覽", "ポップオーバーを表示"),
        "展开图标": ("Expand into Icons", "展開圖示", "アイコンに展開"),
        "自动": ("Automatic", "自動", "自動"),
        "单色": ("Monochrome", "單色", "モノクロ"),
        "实线": ("Solid", "實線", "実線"),
        "渐变": ("Gradient", "漸層", "グラデーション"),
        "分段": ("Segmented", "分段", "セグメント"),
        "渐显": ("Fade", "漸顯", "フェード"),
        "增长": ("Grow", "增長", "グロー"),
        "逐格": ("Snap", "逐格", "スナップ"),
        "隐藏": ("Hidden", "隱藏", "非表示"),
        "图标内": ("Inside Icon", "圖示內", "アイコン内"),
        "图标外": ("Outside Icon", "圖示外", "アイコン外"),
        "形变": ("Morph", "形變", "モーフ"),
        "淡入淡出": ("Fade", "淡入淡出", "フェード"),

        // Settings Sidebar & Tabs
        "指示器": ("Indicator", "指示器", "インジケーター"),
        "弹层": ("Popover", "彈層", "ポップオーバー"),
        "通用": ("General", "一般", "一般"),
        "设置窗口外观": ("Settings Appearance", "設定視窗外觀", "設定ウィンドウの外観"),

        // Indicator Tab
        "预览": ("PREVIEW", "預覽", "プレビュー"),
        "实时": ("Live", "即時", "ライブ"),
        "低": ("Low", "低", "低"),
        "高": ("High", "高", "高"),
        "槽位": ("Slot", "槽位", "スロット"),
        "样式": ("Style", "樣式", "スタイル"),
        "显示百分比": ("Show Percentage", "顯示百分比", "パーセントを表示"),
        "分段填充": ("Segment Fill", "分段填充", "セグメントの塗り"),
        "图标": ("Icon", "圖示", "アイコン"),
        "粗细": ("Thickness", "粗細", "太さ"),
        "细": ("Thin", "細", "細い"),
        "标准": ("Regular", "標準", "標準"),
        "粗": ("Bold", "粗", "太い"),
        "大小": ("Size", "大小", "サイズ"),
        "图标大小": ("Icon Size", "圖示大小", "アイコンサイズ"),
        "圆角": ("Roundness", "圓角", "角丸"),
        "显示背景轨道": ("Show Tracks", "顯示背景軌道", "トラックを表示"),
        "颜色": ("Colors", "顏色", "カラー"),

        // Popover Tab
        "总览项目": ("Rows", "總覽項目", "表示項目"),
        "拖动左侧手柄可调整顺序": ("Drag the handle on the left to reorder rows.", "拖動左側手柄可調整順序", "左のハンドルをドラッグして並び替え"),
        "恢复默认顺序": ("Reset Order", "恢復預設順序", "順序をリセット"),
        "更多详情": ("More Details", "更多詳情", "詳細表示"),
        "显示详情": ("Show details", "顯示詳情", "詳細を表示"),
        "在总览每行下方显示第二行补充信息": ("Adds a second line to rows for more details.", "在總覽每行下方顯示第二行補充資訊", "各項目の下に2行目の補足情報を表示します"),
        "切换 Wi-Fi 与蓝牙设备": ("Switch Wi-Fi networks and Bluetooth devices", "切換 Wi-Fi 與藍牙裝置", "Wi-Fi ネットワークと Bluetooth デバイスを切替"),
        "实验性": ("Experimental", "實驗性", "実験的"),
        "直接在弹层中切换网络和连接/断开已配对设备": ("Switch Wi-Fi and connect Bluetooth devices straight from FoldBar.", "直接在彈層中切換網路和連線／中斷已配對裝置", "ポップオーバーから直接 Wi-Fi 切替や Bluetooth 接続を行います"),
        "配置方案": ("Profiles", "配置方案", "プロファイル"),
        "显示配置方案": ("Show Profiles", "顯示配置方案", "プロファイルを表示"),
        "当前图标": ("Current Icon", "目前圖示", "現在のアイコン"),
        "使用图标": ("Use Icon", "使用圖示", "アイコンを使用"),
        "更换方案图标": ("Change Profile Icon", "更換方案圖示", "プロファイルアイコンを変更"),
        "已应用": ("Applied", "已套用", "適用中"),
        "应用": ("Apply", "套用", "適用"),
        "删除%@": ("Delete %@", "刪除 %@", "%@ を削除"),
        "输入方案名称…": ("Profile name…", "輸入方案名稱…", "プロファイル名を入力…"),
        "保存": ("Save", "儲存", "保存"),
        "取消": ("Cancel", "取消", "キャンセル"),
        "保存当前组合": ("Save what's showing now", "儲存目前組合", "現在の構成を保存"),
        "补回默认方案": ("Restore Starter Profiles", "補回預設方案", "初期プロファイルを復元"),
        "显示%@": ("Show %@", "顯示 %@", "%@ を表示"),
        "上移%@": ("Move %@ Up", "上移 %@", "%@ を上へ移動"),
        "下移%@": ("Move %@ Down", "下移 %@", "%@ を下へ移動"),

        // General Tab
        "启动": ("Startup", "啟動", "起動"),
        "登录时启动折栏": ("Launch FoldBar at login", "登入時啟動折欄", "ログイン時に FoldBar を起動"),
        "需要在系统登录项设置中允许折栏": ("Approve FoldBar in System Settings > Login Items.", "需要在系統登入項目設定中允許折欄", "システム設定の「ログイン項目」で許可が必要です"),
        "打开登录项设置": ("Open Login Items", "開啟登入項目設定", "ログイン項目を開く"),
        "更新": ("Updates", "更新", "アップデート"),
        "版本 %@": ("Version %@", "版本 %@", "バージョン %@"),
        "检查更新": ("Check for Updates", "檢查更新", "アップデートを確認"),
        "正在检查更新…": ("Checking…", "正在檢查更新…", "確認しています…"),
        "正在下载更新…": ("Downloading…", "正在下載更新…", "ダウンロードしています…"),
        "重新打开": ("Relaunch", "重新開啟", "再起動"),
        "下载并重新打开": ("Download and Relaunch", "下載並重新開啟", "ダウンロードして再起動"),
        "重试": ("Try Again", "重試", "再試行"),
        "已是最新版本": ("FoldBar is up to date.", "已是最新版本", "最新バージョンです。"),
        "发现新版本 %@": ("FoldBar %@ is ready.", "發現新版本 %@", "FoldBar %@ が利用できます。"),
        "下载已校验。重新打开折栏后会换成这个版本。": ("The download is signed. Relaunch to switch to it.", "下載已校驗。重新開啟折欄後會換成這個版本。", "署名を確認しました。再起動するとこのバージョンに切り替わります。"),
        "稍后": ("Later", "稍後", "後で"),
        "无法检查更新。": ("Couldn’t check for updates.", "無法檢查更新。", "アップデートを確認できませんでした。"),
        "无法解压更新。": ("Couldn’t unpack the update.", "無法解壓縮更新。", "アップデートを展開できませんでした。"),
        "下载的更新未通过签名校验。": ("The download failed signature checks.", "下載的更新未通過簽章校驗。", "ダウンロードの署名を確認できませんでした。"),
        "无法写入折栏所在的文件夹。": ("FoldBar can’t be replaced in its current folder.", "無法寫入折欄所在的檔案夾。", "今のフォルダにある FoldBar は置き換えられません。"),
        "请先把折栏移到“应用程序”文件夹，再更新。": ("Move FoldBar to the Applications folder, then update.", "請先把折欄移到「應用程式」檔案夾，再更新。", "アプリケーションフォルダに移してからアップデートしてください。"),
        "开发构建不会被发布版替换。": ("Development builds are not replaced by a release.", "開發建置不會被發布版替換。", "開発ビルドはリリース版で置き換えられません。"),
        "发布版会自动检查 GitHub 上的新版本，并在校验签名后替换。": ("Release builds check GitHub and replace themselves only after the signature checks out.", "發布版會自動檢查 GitHub 上的新版本，並在校驗簽章後替換。", "リリース版は GitHub を確認し、署名の確認後にだけ置き換わります。"),
        "悬停": ("Hover", "懸停", "ホバー"),
        "悬停在折栏图标上时": ("When hovering over FoldBar icon", "懸停在折欄圖示上時", "アイコンにカーソルを合わせたとき"),
        "延迟": ("Delay", "延遲", "遅延"),
        "立即": ("Instant", "立即", "即時"),
        "%@ 秒": ("%@s", "%@ 秒", "%@ 秒"),
        "悬停在图标上时展开三个独立入口，点击任意一项即可查看详情。": ("Hover and the icon opens up. Click any piece to see more.", "懸停在圖示上時展開三個獨立入口，點擊任意一項即可檢視詳情。", "ホバーでアイコンが3つに展開します。クリックで詳細を開きます。"),
        "悬停在图标上时自动打开系统总览弹层，移开指针后关闭。": ("Hover to open the overview popover automatically; move away to close.", "懸停在圖示上時自動開啟系統總覽彈層，移開游標後關閉。", "ホバーで自動的に概要ポップオーバーを開きます。"),
        "仅在点击菜单栏图标时打开系统总览。": ("Click the menu bar icon to open the overview popover.", "僅在點擊選單列圖示時開啟系統總覽。", "メニューバーのアイコンをクリックしたときのみ開きます。"),
        "动画": ("Animation", "動畫", "アニメーション"),
        "动画时长": ("Animation Duration", "動畫時長", "アニメーション時間"),
        "关闭": ("Off", "關閉", "オフ"),
        "自动收合": ("Collapse after", "自動收合", "折りたたむまでの時間"),
        "电量百分比": ("Battery percentage", "電量百分比", "バッテリー残量表示"),
        "水平翻转": ("Flip horizontally", "水平翻轉", "左右反転"),
        "始终展开图标": ("Always keep expanded", "始終展開圖示", "常に展開する"),
        "右键打开总览弹层": ("Right-click opens main popover", "右鍵開啟總覽彈層", "右クリックで概要を開く"),
        "菜单栏": ("Menu Bar", "選單列", "メニューバー"),
        "折叠其他菜单栏图标": ("Collapse Other Menu Bar Icons", "折疊其他選單列圖示", "ほかのメニューバーアイコンを隠す"),
        "展开其他菜单栏图标": ("Show Other Menu Bar Icons", "展開其他選單列圖示", "ほかのメニューバーアイコンを表示"),
        "取消折叠菜单栏图标": ("Cancel Collapsing Menu Bar Icons", "取消折疊選單列圖示", "メニューバーアイコンを隠す操作を取り消す"),
        "菜单栏折叠分隔线": ("Menu Bar Divider", "選單列折疊分隔線", "メニューバーの区切り線"),
        "按住 ⌘ 拖动图标。点击折叠按钮可隐藏其左侧的应用图标，首次使用需授权辅助功能。": ("Hold ⌘ while dragging icons. Click the collapse button to hide app icons to its left. The first use requires Accessibility access.", "按住 ⌘ 拖曳圖示。點擊折疊按鈕可隱藏其左側的應用程式圖示，首次使用需允許輔助使用。", "⌘ を押しながらアイコンを移動します。折りたたみボタンをクリックすると左側のアプリアイコンが隠れます。初回はアクセシビリティの許可が必要です。"),
        "按住 ⌘ 把要折叠的图标移到分隔线左侧，把折栏图标和折叠按钮留在右侧。": ("Hold ⌘ and drag the icons you want to hide to the left of the divider. Keep FoldBar and the collapse button on its right.", "按住 ⌘ 將要折疊的圖示移到分隔線左側，將折欄圖示和折疊按鈕留在右側。", "⌘ を押しながら隠したいアイコンを区切り線の左側に移動します。FoldBar と折りたたみボタンは右側に置きます。"),
        "请将折栏放到 /Applications 后重新打开，再折叠菜单栏图标。": ("Move FoldBar to /Applications and reopen it before collapsing menu bar icons.", "請將折欄放到 /Applications 後重新開啟，再折疊選單列圖示。", "FoldBar を /Applications に移動して開き直してから、メニューバーアイコンを隠してください。"),
        "当前 macOS 无法折叠其他菜单栏图标。": ("This version of macOS cannot collapse other menu bar icons.", "目前的 macOS 無法折疊其他選單列圖示。", "このバージョンの macOS では、ほかのメニューバーアイコンを隠せません。"),
        "请在「系统设置 → 隐私与安全性 → 辅助功能」允许折栏，然后再点一次。": ("Allow FoldBar in System Settings → Privacy & Security → Accessibility, then click again.", "請在「系統設定 → 隱私權與安全性 → 輔助使用」允許折欄，再點一次。", "「システム設定 → プライバシーとセキュリティ → アクセシビリティ」で FoldBar を許可し、もう一度クリックしてください。"),
        "折叠按钮的位置暂不可用，请再试一次。": ("The collapse button position is unavailable. Try again.", "暫時無法取得折疊按鈕的位置，請再試一次。", "折りたたみボタンの位置を取得できません。もう一度お試しください。"),
        "按住 ⌘，把要折叠的应用图标拖到按钮左侧，再点击按钮。": ("Hold ⌘ and drag the app icons you want to hide to the left of the button, then click it.", "按住 ⌘ 將要折疊的應用程式圖示拖到按鈕左側，再點擊按鈕。", "⌘ を押しながら隠したいアプリアイコンをボタンの左側に移動し、ボタンをクリックしてください。"),
        "菜单栏自动收起": ("Auto-Collapse Menu Bar", "選單列自動收合", "メニューバーを自動で折りたたむ"),
        "收起延时": ("Collapse Delay", "收合延遲", "折りたたみまでの時間"),
        "启用菜单栏自动收起": ("Enable Auto-Collapse", "啟用選單列自動收合", "自動折りたたみを有効にする"),
        "关闭菜单栏自动收起": ("Disable Auto-Collapse", "關閉選單列自動收合", "自動折りたたみを無効にする"),
        "始终隐藏区": ("Always Hidden Section", "永遠隱藏區", "常に隠す領域"),
        "始终隐藏区分隔线": ("Always Hidden Divider", "永遠隱藏區分隔線", "常に隠す領域の区切り線"),
        "请把始终隐藏区的分隔线拖到普通折叠区左侧。": ("Drag the Always Hidden divider to the left of the folded section.", "請將永遠隱藏區的分隔線拖到一般折疊區左側。", "常に隠す領域の区切り線を折りたたみ領域の左側へ移動してください。"),
        "按住 ⌥ 点击折叠按钮，可隐藏或显示分隔线及最左侧的始终隐藏区。": ("Option-click the fold button to hide or show the dividers and the far-left Always Hidden section.", "按住 ⌥ 點擊折疊按鈕，可以隱藏或顯示分隔線及最左側的永遠隱藏區。", "⌥ を押しながら折りたたみボタンをクリックすると、区切り線と左端の常に隠す領域の表示が切り替わります。"),
        "悬停菜单栏时展开": ("Expand When Hovering Over Menu Bar", "懸停選單列時展開", "メニューバーにカーソルを合わせて展開"),
        "展开时使用完整菜单栏": ("Use Full Menu Bar When Expanded", "展開時使用完整選單列", "展開中にメニューバー全体を使う"),
        "启动时打开设置": ("Open Settings on Launch", "啟動時開啟設定", "起動時に設定を開く"),
        "折叠快捷键": ("Menu Bar Shortcut", "折疊快速鍵", "折りたたみショートカット"),
        "录制快捷键": ("Record Shortcut", "錄製快速鍵", "ショートカットを入力"),
        "按下快捷键": ("Press Shortcut", "按下快速鍵", "キーを押してください"),
        "清除快捷键": ("Clear Shortcut", "清除快速鍵", "ショートカットを消去"),
        "该快捷键无法注册，请换一个组合。": ("This shortcut is unavailable. Choose another key combination.", "無法註冊此快速鍵，請換一個組合。", "このショートカットは登録できません。別の組み合わせを選んでください。"),
        "暂时无法折叠菜单栏图标，请再试一次。": ("The menu bar icons could not be collapsed. Try again.", "暫時無法折疊選單列圖示，請再試一次。", "メニューバーアイコンを隠せませんでした。もう一度お試しください。"),
        "请按住 ⌘，把分隔线拖到折叠按钮和折栏图标左侧，再点击折叠按钮。": ("Hold ⌘ and drag the divider to the left of both the collapse button and FoldBar, then click the collapse button.", "請按住 ⌘ 將分隔線拖到折疊按鈕和折欄圖示左側，再點擊折疊按鈕。", "⌘ を押しながら区切り線を折りたたみボタンと FoldBar の左側に移動し、折りたたみボタンをクリックしてください。"),
        "状态提示": ("Moments", "狀態提示", "モーメント"),
        "显示状态提示": ("Show moments", "顯示狀態提示", "モーメントを表示"),
        "接入电源、切换音频设备、调节音量或网络变化时在原图标内短暂动态提示": ("Shows a quick heads-up inside the icon when power, audio, volume, or network changes.", "接入電源、切換音訊裝置、調整音量或網路變化時在原圖示內短暫動態提示", "電源・オーディオ・音量・ネットワークの変化をアイコン内で一時的に通知します"),
        "在菜单栏预览": ("Preview in menu bar", "在選單列預覽", "メニューバーでプレビュー"),
        "充电": ("Charging", "充電", "充電"),
        "耳机": ("Audio", "耳機", "オーディオ"),
        "低电量": ("Low Battery", "低電量", "低電力"),
        "帮助": ("Help", "說明", "ヘルプ"),
        "快速浏览折栏的全部功能与交互": ("A quick look at everything FoldBar can do.", "快速瀏覽折欄的全部功能與互動", "FoldBar のすべての機能を素早く確認します"),
        "查看导览": ("Show Tour", "檢視導覽", "ツアーを見る"),
        "按住 ⌘ 拖动菜单栏图标，可将折栏移到控制中心旁边。": ("Hold ⌘ and drag the menu bar icon to place FoldBar next to Control Center.", "按住 ⌘ 拖動選單列圖示，可將折欄移到控制中心旁邊。", "⌘ キーを押しながらドラッグすると、コントロールセンターの隣へ移動できます。"),

        // Pro Showcase
        "三项状态合而为一，重塑你的菜单栏。": ("The menu bar, reimagined.", "三項狀態合而為一，重塑你的選單列。", "3つのステータスを1つに。メニューバーを再定義。"),
        "CPU · Aurora 渐变": ("CPU · Aurora gradient", "CPU · Aurora 漸層", "CPU · Aurora グラデーション"),
        "一个图标，悬停即展开": ("One icon. Unfolds on hover.", "一個圖示，懸停即展開", "ホバーで広がる1つのアイコン"),
        "悬停或点击展开": ("Hover or click to unfold", "懸停或點擊展開", "ホバーまたはクリックで展開"),
        "打造专属指示器": ("Make FoldBar yours", "打造專屬指示器", "自分好みのデザインに"),
        "一键应用 %@ 风格": ("Apply %@ preset", "一鍵套用 %@ 風格", "%@ スタイルを適用"),
        "实时状态提示": ("Live moments", "即時狀態提示", "ライブモーメント"),
        "点击在菜单栏试看": ("Click to preview in menu bar", "點擊在選單列試看", "クリックしてメニューバーで試す"),
        "在顶部菜单栏预览这条状态提示": ("Preview this live moment in the menu bar", "在頂部選單列預覽這條狀態提示", "メニューバーでこのモーメントをプレビュー"),
        "详情与配置方案": ("Details and profiles", "詳情與配置方案", "詳細表示とプロファイル"),
        "观看交互导览": ("See FoldBar in Action", "觀看互動導覽", "インタラクティブツアーを見る"),
        "全部 Pro 能力已启用": ("All Pro features unlocked", "全部 Pro 能力已啟用", "すべての Pro 機能が有効"),
        "本地完整版": ("Full Local Edition", "本機完整版", "ローカル完全版"),
        "自定义槽位、悬停展开、渐变与分段样式、实时提示及方案切换均已免费开放。": ("Custom slots, hover unfold, gradients, live moments, and profiles are all included locally.", "自訂槽位、懸停展開、漸層與分段樣式、即時提示及方案切換均已免費開放。", "スロット変更・ホバー展開・グラデーション・モーメント・プロファイルをすべて無料で利用できます。"),
        "去定制图标": ("Customize Icon", "去自訂圖示", "アイコンをカスタマイズ"),

        // Popover Overview & Details
        "尚未选择要显示的指标": ("No metrics selected to display", "尚未選擇要顯示的指標", "表示する項目が選択されていません"),
        "在设置中配置…": ("Configure in Settings…", "在設定中配置…", "設定で構成…"),
        "切换方案 %@": ("Switch to profile %@", "切換方案 %@", "プロファイル %@ に切替"),
        "打开系统%@设置…": ("Open %@ Settings…", "開啟系統%@設定…", "%@ のシステム設定を開く…"),
        "打开活动监视器…": ("Open Activity Monitor…", "開啟活動監視器…", "アクティビティモニタを開く…"),
        "打开系统电池设置…": ("Open Battery Settings…", "開啟系統電池設定…", "バッテリー設定を開く…"),
        "打开系统存储设置…": ("Open Storage Settings…", "開啟系統儲存空間設定…", "ストレージ設定を開く…"),
        "打开系统网络设置…": ("Open Network Settings…", "開啟系統網路設定…", "ネットワーク設定を開く…"),
        "最近一分钟": ("Last minute", "最近一分鐘", "直近1分間"),
        "下载": ("Download", "下載", "ダウンロード"),
        "上传": ("Upload", "上傳", "アップロード"),
        "正在读取…": ("Loading…", "正在讀取…", "読み込み中…"),
        "最近一分钟的上下行速率曲线": ("Network throughput over the last minute", "最近一分鐘的上下行速率曲線", "直近1分間の送受信速度グラフ"),
        "最近一分钟的 CPU 使用率曲线": ("CPU usage over the last minute", "最近一分鐘的 CPU 使用率曲線", "直近1分間の CPU 使用率グラフ"),

        // Metrics Data & Facts
        "正在采样": ("Sampling…", "正在取樣", "計測中…"),
        "等待下一次采样": ("Waiting for next sample", "等待下一次取樣", "次の計測を待機中"),
        "无法读取处理器状态": ("Unable to read CPU state", "無法讀取處理器狀態", "CPU 状態を読み取れません"),
        "正常": ("Nominal", "正常", "正常"),
        "略高": ("Fair", "略高", "やや高い"),
        "较高": ("Serious", "較高", "高い"),
        "过热": ("Critical", "過熱", "高温"),
        "未知": ("Unknown", "未知", "不明"),
        "用户 %@ · 系统 %@": ("User %@ · System %@", "使用者 %@ · 系統 %@", "ユーザ %@ · システム %@"),
        "用户": ("User", "使用者", "ユーザ"),
        "系统使用": ("System", "系統", "システム"),
        "空闲": ("Idle", "閒置", "アイドル"),
        "逻辑核心": ("Logical Cores", "邏輯核心", "論理コア"),
        "%d 核": ("%d cores", "%d 核", "%d コア"),
        "负载 · 1 / 5 / 15 分钟": ("Load (1 / 5 / 15 min)", "負載 · 1 / 5 / 15 分鐘", "負荷平均 (1 / 5 / 15分)"),
        "温度状态": ("Thermal State", "溫度狀態", "温度状態"),
        "开机时长": ("Uptime", "開機時長", "稼働時間"),
        "%d 天 %d 小时 %d 分": ("%dd %dh %dm", "%d 天 %d 小時 %d 分", "%d日 %d時間 %d分"),
        "无法读取内存状态": ("Unable to read memory state", "無法讀取記憶體狀態", "メモリ状態を読み取れません"),
        "应用内存（估算）": ("App Memory (est.)", "應用程式記憶體（估算）", "アプリメモリ（推定）"),
        "锁定内存": ("Wired Memory", "固定記憶體", "確保済みメモリ"),
        "压缩内存": ("Compressed", "壓縮記憶體", "圧縮メモリ"),
        "缓存文件": ("Cached Files", "快取檔案", "キャッシュされたファイル"),
        "物理内存": ("Physical Memory", "實體記憶體", "物理メモリ"),
        "无法读取电源状态": ("Unable to read power state", "無法讀取電源狀態", "電源状態を読み取れません"),
        "电池容量未知": ("Battery capacity unknown", "電池容量未知", "バッテリー容量不明"),
        "正在充电": ("Charging", "正在充電", "充電中"),
        "已充满": ("Fully Charged", "已充滿", "フル充電"),
        "已接入电源": ("Plugged In", "已接入電源", "電源接続中"),
        "电池供电": ("On Battery", "電池供電", "バッテリー駆動"),
        "电源来源": ("Power Source", "電源來源", "電源"),
        "电源适配器": ("Power Adapter", "電源轉接器", "電源アダプタ"),
        "内置电池": ("Internal Battery", "內建電池", "内蔵バッテリー"),
        "低电量模式": ("Low Power Mode", "低耗電模式", "低電力モード"),
        "能耗模式": ("Energy Mode", "電力模式", "エネルギーモード"),
        "低能耗": ("Low Power", "低耗電", "低電力"),
        "高能耗": ("High Power", "高耗電", "高出力"),
        "使用电池": ("On Battery", "使用電池", "バッテリー使用時"),
        "使用电源适配器": ("On Power Adapter", "使用電源轉接器", "電源アダプタ使用時"),
        "启用免密切换…": ("Enable Password-Free Switching…", "啟用免密切換…", "パスワードなしの切り替えを有効にする…"),
        "启用后，此账户下的应用可免密调整能耗模式。待应用：%@ · %@。": ("Once enabled, apps under this account can change Energy Mode without a password. Pending change: %@ · %@.", "啟用後，此帳戶下的 App 可免密調整電力模式。待套用：%@ · %@。", "有効にすると、このアカウントのアプリはパスワードなしでエネルギーモードを変更できます。適用する変更：%@ · %@。"),
        "无法更改能耗模式，可在系统电池设置中调整。": ("Couldn’t change Energy Mode. You can change it in Battery settings.", "無法變更電力模式，可在系統電池設定中調整。", "エネルギーモードを変更できませんでした。システムのバッテリー設定で変更できます。"),
        "已开启": ("On", "已開啟", "オン"),
        "已关闭": ("Off", "已關閉", "オフ"),
        "预计充满": ("Time to Full", "預計充滿", "充電完了まで"),
        "预计可用": ("Time Remaining", "預計可用", "残り時間"),
        "%d 小时 %d 分": ("%dh %dm", "%d 小時 %d 分", "%d時間 %d分"),
        "估算中": ("Calculating…", "估算中", "計算中…"),
        "最大容量（估算）": ("Max Capacity (est.)", "最大容量（估算）", "最大容量（推定）"),
        "循环次数": ("Cycle Count", "循環次數", "充放電回数"),
        "未检测到内置电池": ("No internal battery", "未偵測到內建電池", "内蔵バッテリーなし"),
        "未检测到无线网卡": ("No Wi-Fi interface", "未偵測到無線網卡", "Wi-Fi インターフェースなし"),
        "以太网": ("Ethernet", "乙太網路", "Ethernet"),
        " · 正使用以太网": (" · Using Ethernet", " · 正使用乙太網路", " · Ethernet 使用中"),
        "Wi-Fi 已关闭": ("Wi-Fi is Off", "Wi-Fi 已關閉", "Wi-Fi はオフ"),
        "Wi-Fi 已开启": ("Wi-Fi is On", "Wi-Fi 已開啟", "Wi-Fi はオン"),
        "Wi-Fi 已开启 · 连接状态未知": ("Wi-Fi On · Status unknown", "Wi-Fi 已開啟 · 連線狀態未知", "Wi-Fi オン · 接続状態不明"),
        "未连接": ("Not Connected", "未連線", "未接続"),
        "已连接": ("Connected", "已連線", "接続済み"),
        "无可用互联网路径": ("No Internet", "無可用網際網路路徑", "インターネット接続なし"),
        "无互联网路径": ("No Internet", "無網際網路路徑", "インターネットなし"),
        "计费 Wi-Fi · 可能是个人热点": ("Metered · Possible Hotspot", "計費 Wi-Fi · 可能是個人熱點", "従量制 · テザリングの可能性"),
        "信号强度 %d dBm": ("Signal %d dBm", "訊號強度 %d dBm", "信号強度 %d dBm"),
        "无线链路已连接": ("Wireless link active", "無線鏈路已連線", "ワイヤレス接続中"),
        "启动卷容量未知": ("Startup volume unknown", "啟動卷容量未知", "起動ボリューム不明"),
        "可用 %@ / %@": ("%@ free of %@", "可用 %@ / %@", "空き %@ / %@"),
        "可用 %@": ("%@ free", "可用 %@", "空き %@"),
        "%@ · 启动卷": ("%@ · Startup", "%@ · 啟動卷", "%@ · 起動ディスク"),
        "未检测到输出设备": ("No output device", "未偵測到輸出裝置", "出力デバイスなし"),
        "静音": ("Muted", "靜音", "消音"),
        "取消静音": ("Unmute", "取消靜音", "消音解除"),
        "默认输出设备": ("Default Output", "預設輸出裝置", "デフォルト出力"),
        "设备调节": ("Device Control", "裝置調節", "デバイス制御"),
        "输出设备自行控制音量": ("Volume controlled by device", "輸出裝置自行控制音量", "デバイス側で音量を制御"),
        "打开蓝牙详情可授权读取": ("Open Bluetooth to grant access", "開啟藍牙詳情可授權讀取", "Bluetooth 詳細を開いて権限を許可"),
        "蓝牙访问已关闭": ("Bluetooth access denied", "藍牙存取已關閉", "Bluetooth アクセスが拒否されました"),
        "蓝牙访问受限": ("Bluetooth access restricted", "藍牙存取受限", "Bluetooth アクセスが制限されています"),
        "蓝牙权限未知": ("Bluetooth permission unknown", "藍牙權限未知", "Bluetooth 権限不明"),
        "未检测到蓝牙控制器": ("No Bluetooth controller", "未偵測到藍牙控制器", "Bluetooth コントローラなし"),
        "蓝牙电源已关闭": ("Bluetooth is Off", "藍牙電源已關閉", "Bluetooth はオフ"),
        "暂时无法读取蓝牙设备": ("Unable to read Bluetooth devices", "暫時無法讀取藍牙裝置", "Bluetooth デバイスを読み取れません"),
        "%d 台已连接": ("%d Connected", "%d 台已連線", "%d台接続中"),
        "无已配对设备": ("No paired devices", "無已配對裝置", "ペアリング済みデバイスなし"),
        "已配对 %d 台": ("%d paired", "已配對 %d 台", "%d台ペアリング済み"),
        "未检测到显示器": ("No displays detected", "未偵測到顯示器", "ディスプレイなし"),
        "%d 台": ("%d", "%d 台", "%d台"),
        "主屏 %d × %d": ("Main %d × %d", "主螢幕 %d × %d", "メイン %d × %d"),
        "网络接口": ("Network", "網路介面", "ネットワーク"),
        "离线": ("Offline", "離線", "オフライン"),
        "没有默认网络接口": ("No active network interface", "沒有預設網路介面", "有効なネットワークがありません"),
        "正在采样 · %@": ("Sampling · %@", "正在取樣 · %@", "計測中 · %@"),
        "连接方式": ("Connection", "連線方式", "接続方式"),
        "暂时无法读取接口计数": ("Unable to read traffic counters", "暫時無法讀取介面計數", "トラフィック情報を読み取れません"),

        // Moments
        "已拔下电源": ("Unplugged", "已拔下電源", "電源が外されました"),
        "电池已充满": ("Battery Full", "電池已充滿", "フル充電になりました"),
        "电量剩余 %@": ("Battery at %@", "電量剩餘 %@", "バッテリー残量 %@"),
        "电量剩余 10%": ("Battery at 10%", "電量剩餘 10%", "バッテリー残量 10%"),
        "已开启低电量模式": ("Low Power Mode On", "已開啟低耗電模式", "低電力モード オン"),
        "已关闭低电量模式": ("Low Power Mode Off", "已關閉低耗電模式", "低電力モード オフ"),
        "音频输出 · %@": ("Audio · %@", "音訊輸出 · %@", "オーディオ出力 · %@"),
        "AirPods Pro 已连接": ("AirPods Pro connected", "AirPods Pro 已連線", "AirPods Pro に接続"),
        "已静音": ("Muted", "已靜音", "ミュート"),
        "已取消静音": ("Unmuted", "已取消靜音", "ミュート解除"),
        "已挂载 %@": ("Mounted %@", "已掛載 %@", "%@ をマウント"),
        "已移除 %@": ("Ejected %@", "已退出 %@", "%@ を取り出し"),
        "网络已恢复": ("Back Online", "網路已恢復", "ネットワーク復帰"),
        "网络已断开": ("Network Offline", "網路已中斷", "ネットワーク切断"),
        "已加入 %@": ("Joined %@", "已加入 %@", "%@ に接続"),
        "音量 %@": ("Volume %@", "音量 %@", "音量 %@"),
        "音量 68%": ("Volume 68%", "音量 68%", "音量 68%"),

        // Wi-Fi Panel
        "连接状态未知": ("Connection Status Unknown", "連線狀態未知", "接続状態不明"),
        "未连接网络": ("Not connected", "未連線網路", "未接続"),
        "点击右侧开关开启": ("Turn on Wi-Fi to browse networks", "點擊右側開關開啟", "右のスイッチで Wi-Fi をオン"),
        "刷新无线网络": ("Refresh Wi-Fi Networks", "重新整理無線網路", "Wi-Fi ネットワークを更新"),
        "启用 Wi-Fi 与蓝牙切换": ("Enable Wi-Fi and Bluetooth Switching", "啟用 Wi-Fi 與藍牙切換", "Wi-Fi と Bluetooth の切り替えを有効にする"),
        "macOS 需要位置权限才能显示 Wi-Fi 名称及附近网络。": ("macOS requires Location access to show Wi-Fi names and nearby networks.", "macOS 需要位置權限才能顯示 Wi-Fi 名稱及附近網路。", "Wi-Fi 名と周辺ネットワークの表示には macOS の位置情報権限が必要です。"),
        "允许位置访问": ("Allow Location Access", "允許位置存取", "位置情報アクセスを許可"),
        "位置隐私设置": ("Location Privacy Settings", "位置隱私設定", "位置情報のプライバシー設定"),
        "断开当前网络": ("Disconnect", "中斷目前網路", "接続を解除"),
        "已知网络": ("Known Networks", "已知網路", "既知のネットワーク"),
        "附近网络": ("Other Networks", "附近網路", "その他のネットワーク"),
        "不在范围内": ("Out of Range", "不在範圍內", "圏外"),
        "没有发现可见网络。": ("No visible networks found.", "沒有發現可見網路。", "利用可能なネットワークが見つかりません。"),
        "未找到 Wi-Fi 接口。": ("No Wi-Fi interface found.", "未找到 Wi-Fi 介面。", "Wi-Fi インターフェースが見つかりません。"),
        "当前网络": ("Current Network", "目前網路", "接続中のネットワーク"),
        "加入": ("Join", "加入", "接続"),
        "账户": ("Username", "帳號", "アカウント"),
        "网络密码": ("Password", "網路密碼", "パスワード"),
        "连接": ("Connect", "連線", "接続"),
        "当前 Wi-Fi 已变化，已取消断开操作。": ("Current Wi-Fi changed; disconnect cancelled.", "目前 Wi-Fi 已變化，已取消中斷操作。", "現在の Wi-Fi が変更されたため解除を中止しました。"),
        "动态 WEP": ("Dynamic WEP", "動態 WEP", "動的 WEP"),
        "企业网络": ("Enterprise", "企業網路", "エンタープライズ"),
        "个人网络": ("Personal", "個人網路", "パーソナル"),
        "OWE 过渡": ("OWE Transition", "OWE 過渡", "OWE 移行"),
        "开放": ("Open", "開放", "オープン"),
        "未知认证": ("Unknown Security", "未知認證", "不明なセキュリティ"),

        // Bluetooth Panel & BLE Battery
        "已配对设备": ("Paired Devices", "已配對裝置", "ペアリング済みデバイス"),
        "刷新设备": ("Refresh Devices", "重新整理裝置", "デバイスを更新"),
        "授权后可查看已配对设备与实时电量。": ("Grant Bluetooth access to view paired devices and battery levels.", "授權後可檢視已配對裝置與即時電量。", "権限を許可するとペアリング済みデバイスとバッテリー残量を表示できます。"),
        "读取已配对设备": ("Load Paired Devices", "讀取已配對裝置", "ペアリング済みデバイスを読み込む"),
        "正在读取蓝牙状态…": ("Reading Bluetooth status…", "正在讀取藍牙狀態…", "Bluetooth 状態を読み込み中…"),
        "还没有已配对的设备。": ("No paired Bluetooth devices.", "還沒有已配對的裝置。", "ペアリング済みのデバイスはありません。"),
        "断开": ("Disconnect", "中斷", "解除"),
        "蓝牙访问已关闭。": ("Bluetooth access is turned off.", "藍牙存取已關閉。", "Bluetooth アクセスがオフです。"),
        "蓝牙隐私设置": ("Bluetooth Privacy Settings", "藍牙隱私設定", "Bluetooth プライバシー設定"),
        "此 Mac 的管理策略限制了蓝牙访问。": ("Bluetooth access is restricted by device management.", "此 Mac 的管理原則限制了藍牙存取。", "この Mac の管理ポリシーにより Bluetooth が制限されています。"),
        "蓝牙已关闭。": ("Bluetooth is turned off.", "藍牙已關閉。", "Bluetooth はオフです。"),
        "当前无法读取蓝牙设备。": ("Unable to read Bluetooth devices.", "目前無法讀取藍牙裝置。", "現在 Bluetooth デバイスを読み取れません。"),
        "操作未完成（%d）。请确认设备处于可连接状态。": ("Action did not complete (%d). Make sure the device is reachable.", "操作未完成（%d）。請確認裝置處於可連線狀態。", "操作を完了できませんでした（%d）。デバイスが接続可能か確認してください。"),
        "正在读取电量…": ("Reading battery…", "正在讀取電量…", "バッテリー読み取り中…"),
        "读取已连接低功耗设备电量": ("Read Connected BLE Battery", "讀取已連線低功耗裝置電量", "接続済み BLE バッテリーを読み取る"),
        "读取超时": ("Timed out", "讀取逾時", "タイムアウト"),
        "蓝牙不可用": ("Bluetooth unavailable", "藍牙不可用", "Bluetooth 利用不可"),
        "已连接设备中，没有设备公开标准低功耗蓝牙电量服务。": ("No connected devices expose standard BLE Battery Service.", "已連線裝置中，沒有裝置公開標準低功耗藍牙電量服務。", "標準の BLE バッテリーサービスを公開している接続済みデバイスはありません。"),
        "蓝牙设备": ("Bluetooth Device", "藍牙裝置", "Bluetooth デバイス"),
        "读取中…": ("Reading…", "讀取中…", "読み取り中…"),
        "无法读取": ("Unavailable", "無法讀取", "読み取り不可"),
        "连接已断开": ("Disconnected", "連線已中斷", "接続解除"),
        "未提供电量": ("No battery service", "未提供電量", "バッテリー情報なし"),
        "未提供可读电量": ("Battery not readable", "未提供可讀電量", "読み取り不可"),

        // Sound Panel
        "输出音量": ("Output Volume", "輸出音量", "出力音量"),
        "固定": ("Fixed", "固定", "固定"),
        "当前输出设备自行控制音量，无法在系统内调节。": ("The current output device controls its own volume.", "目前輸出裝置自行控制音量，無法在系統內調節。", "現在の出力デバイスは本体側で音量を制御します。"),
        "输出设备": ("Output", "輸出裝置", "出力デバイス"),
        "输入设备": ("Input", "輸入裝置", "入力デバイス"),
        "未检测到设备": ("No devices found", "未偵測到裝置", "デバイスが見つかりません"),
        "设备 %u": ("Device %u", "裝置 %u", "デバイス %u"),
        "声音设置未生效（%d）": ("Audio change failed (%d)", "聲音設定未生效（%d）", "サウンド設定に失敗しました（%d）"),

        // Display Panel
        "无法读取显示器列表": ("Unable to list displays", "無法讀取顯示器列表", "ディスプレイ一覧を取得できません"),
        "显示器 %d": ("Display %d", "顯示器 %d", "ディスプレイ %d"),
        "显示器已断开，预览已结束": ("Display disconnected; preview ended", "顯示器已中斷，預覽已結束", "ディスプレイが切断されたためプレビューを終了しました"),
        "系统未能完成显示设置（%d）": ("Display update failed (%d)", "系統未能完成顯示設定（%d）", "ディスプレイ設定に失敗しました（%d）"),
        "显示配置已在其他位置变更，预览已结束": ("Display changed elsewhere; preview ended", "顯示配置已在其他位置變更，預覽已結束", "別の場所で設定が変更されたためプレビューを終了しました"),
        "镜像屏共用同一画面，无法单独标记": ("Mirrored displays share one canvas and cannot be identified separately", "鏡像螢幕共用同一畫面，無法單獨標記", "ミラーリング中の画面は個別に識別できません"),
        "无法阻止显示器休眠（%d）": ("Unable to keep display awake (%d)", "無法阻止顯示器休眠（%d）", "スリープ防止を開始できません（%d）"),
        "无法结束防休眠（%d）": ("Unable to release keep-awake (%d)", "無法結束防休眠（%d）", "スリープ防止を解除できません（%d）"),
        "内置": ("Built-in", "內建", "内蔵"),
        "外接": ("External", "外接", "外部"),
        "主显示器 · %@": ("Main Display · %@", "主顯示器 · %@", "メインディスプレイ · %@"),
        "内置显示器": ("Built-in Display", "內建顯示器", "内蔵ディスプレイ"),
        "外接显示器": ("External Display", "外接顯示器", "外部ディスプレイ"),
        "识别": ("Identify", "識別", "識別"),
        "设为主显示器": ("Set as Main Display", "設為主顯示器", "メインに設定"),
        "镜像来源": ("Mirror", "鏡像來源", "ミラーリング"),
        "独立显示": ("Extended", "獨立顯示", "拡張ディスプレイ"),
        "渲染像素": ("Resolution", "算繪像素", "ピクセル数"),
        "色彩配置": ("Color Profile", "色彩描述檔", "カラープロファイル"),
        "动态范围": ("Dynamic Range", "動態範圍", "ダイナミックレンジ"),
        "显示模式": ("Display Mode", "顯示模式", "ディスプレイモード"),
        "%d 秒后恢复原显示模式": ("Reverting in %d seconds", "%d 秒後恢復原顯示模式", "%d 秒後に元のモードへ戻ります"),
        "恢复显示模式失败，可再次尝试": ("Could not revert display mode; try again", "恢復顯示模式失敗，可再次嘗試", "元に戻せませんでした。再試行してください"),
        "恢复": ("Revert", "恢復", "元に戻す"),
        "保留": ("Keep", "保留", "保持"),
        "保持屏幕常亮": ("Keep Display Awake", "保持螢幕常亮", "スリープを防止"),
        "结束时间 %@": ("Until %@", "結束時間 %@", "%@ まで"),
        "持续生效中": ("Indefinitely", "持續生效中", "手動停止まで有効"),
        "停止": ("Stop", "停止", "停止"),
        "开启": ("Start", "開啟", "開始"),
        "直到手动停止": ("Indefinitely", "直到手動停止", "手動で停止するまで"),
        "30 分钟": ("30 minutes", "30 分鐘", "30 分"),
        "%d 小时": ("%d hours", "%d 小時", "%d 時間"),

        // Tour
        "折栏导览": ("FOLDBAR TOUR", "折欄導覽", "FOLDBAR ツアー"),
        "上一步": ("Back", "上一步", "戻る"),
        "下一步": ("Next", "下一步", "次へ"),
        "完成": ("Done", "完成", "完了"),
        "三项读数，一个图标": ("Three readings. One mark.", "三項讀數，一個圖示", "3つの情報、1つのアイコン"),
        "外环、中心与底条各代表一项实时状态。点击菜单栏图标，即可打开完整的系统总览。": ("Ring, center, and bar each show a live reading. Click the mark to open the full overview.", "外環、中心與底條各代表一項即時狀態。點擊選單列圖示，即可開啟完整的系統總覽。", "リング・センター・バーがそれぞれリアルタイムの状態を表示します。クリックで概要を開きます。"),
        "给菜单栏留些空间": ("Make room by the notch", "給選單列留些空間", "メニューバーをすっきり"),
        "按住 ⌘，将折栏拖到控制中心旁边。先在这里试试移动后的菜单栏布局。": ("Hold ⌘ and drag FoldBar next to Control Center. Preview the layout below.", "按住 ⌘，將折欄拖到控制中心旁邊。先在這裡試試移動後的選單列佈局。", "⌘ を押しながらコントロールセンターの隣に配置できます。下の例で試してみてください。"),
        "悬停展开": ("Unfolds on hover", "懸停展開", "ホバーで展開"),
        "将指针停留在图标上，或点一下图标，即时展开为三个独立状态入口。": ("Point at the mark—or click below—to reveal three individual live icons.", "將游標停留在圖示上，或點一下圖示，即時展開為三個獨立狀態入口。", "カーソルを合わせるかクリックすると、3つの独立したアイコンに展開します。"),
        "自由搭配槽位": ("Any metric, any slot", "自由搭配槽位", "自由にスロットをカスタマイズ"),
        "试着更换中心指标。外环、中心与底条都可以在设置中随心组合。": ("Try switching the center metric. Ring, center, and bar can all be customized in Settings.", "試著更換中心指標。外環、中心與底條都可以在設定中隨心組合。", "センターの指標を切り替えてみてください。すべてのスロットを設定で自由に変更できます。"),
        "定制你的风格": ("Make it yours", "自訂你的風格", "お好みのカラーとスタイル"),
        "切换 9 套配色方案与渐变外环，深浅外观同样清晰精致。": ("Choose from 9 palettes and gradient rings that shine in both Light and Dark mode.", "切換 9 套配色方案與漸層外環，深淺外觀同樣清晰精緻。", "9つのカラーとグラデーションで、ライト・ダーク両モードに美しく馴染みます。"),
        "留意状态变化": ("Live moments", "留意狀態變化", "ライブモーメント"),
        "接入电源、切换音频、加入 Wi-Fi 或挂载磁盘时，菜单栏会短暂提示。": ("Power, audio output, Wi-Fi, and disk changes briefly animate right inside the mark.", "接入電源、切換音訊、加入 Wi-Fi 或掛載磁碟時，選單列會短暫提示。", "電源・オーディオ・Wi-Fi・ディスクの変化をアイコン内でさりげなくお知らせします。"),
        "一目了然的系统总览": ("Everything, one click away", "一目了然的系統總覽", "ワンクリックで詳細へ"),
        "自由开关每行的第二行详情、调整排序，并随时查看各指标的实时详情。": ("Toggle second-line details, reorder rows, and drill into live controls anytime.", "自由開關每行的第二行詳情、調整排序，並隨時檢視各指標的即時詳情。", "2行目の詳細表示や並び順を自由にカスタマイズし、各詳細パネルへすぐアクセスできます。"),
        "一键切换配置方案": ("Switch profiles anytime", "一鍵切換配置方案", "プロファイルを瞬時に切替"),
        "在日常、工作与专注之间即时切换三槽组合，也可以保存属于你的方案。": ("Swap between Everyday, Work, and Focus—or save your own custom combinations.", "在日常、工作與專注之間即時切換三槽組合，也可以儲存屬於你的方案。", "日常・仕事・集中の組み合わせを瞬時に切り替えたり、独自プロファイルを保存できます。"),
        "访达": ("Finder", "Finder", "Finder"),
        "移回原位": ("Reset Position", "移回原位", "元の位置へ戻す"),
        "移到控制中心旁": ("Move beside Control Center", "移到控制中心旁", "コントロールセンターの隣へ"),
        "收合示例图标": ("Collapse Demo Icon", "收合範例圖示", "デモアイコンを折りたたむ"),
        "展开示例图标": ("Expand Demo Icon", "展開範例圖示", "デモアイコンを展開"),
        "中心指标": ("Center Metric", "中心指標", "センター指標"),
        "模拟下一次变化": ("Simulate Next Moment", "模擬下一次變化", "次の変化をシミュレーション"),
        "已用 12.0 GB / 24.0 GB": ("12.0 GB of 24.0 GB", "已用 12.0 GB / 24.0 GB", "12.0 GB / 24.0 GB 使用中"),
        "显示第二行详情": ("Show second-line details", "顯示第二行詳情", "2行目の詳細を表示"),
        "三槽图标预览": ("Indicator Preview", "三槽圖示預覽", "インジケータープレビュー")
    ]
}

func L(_ key: String) -> String {
    L10n.text(key)
}

func Lf(_ key: String, _ args: CVarArg...) -> String {
    String(format: L10n.text(key), arguments: args)
}
