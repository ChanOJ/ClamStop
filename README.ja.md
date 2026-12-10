<p align="center">
  <img src="https://sleepsteward.mach73.eu/img/icon-256.png" width="128" height="128" alt="">
</p>

<h1 align="center">Sleep Steward</h1>

<!-- Translation of README.md: keep it in step with it. Lead: the app's About tagline; summary: docs/brand.md (section 5b). -->
<p align="center">
  <a href="README.md">English</a> |
  <a href="README.de.md">Deutsch</a> |
  <a href="README.es.md">Español</a> |
  <a href="README.fr.md">Français</a> |
  <a href="README.ja.md">日本語</a> |
  <a href="README.zh-Hans.md">简体中文</a>
</p>

ふたを閉じたとき、外部ディスプレイを接続したとき、時間のかかる処理を実行したままにするときのMacBookのスリープ動作を細かく設定できます。

AIエージェント、アプリ、コマンドが作業している間、または好きなだけMacのスリープを防ぎ、作業が終わったらスリープさせることができます。外部ディスプレイを接続していても、ふたを閉じたらスリープさせることができ、スリープ中のMacはハイバネーションしてバッテリーを節約できます。あとはルールと保護機能（温度、電源アダプタ、バッテリー）が引き受けます。

ふだんは複数のアプリが必要なことを、ひとつのアプリで。すべての機能を無料で使えて、これからも無料です。

macOS 14 Sonoma以降（AppleシリコンまたはIntel）が必要です。

Webサイト：<https://sleepsteward.mach73.eu/ja/>

<p align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://sleepsteward.mach73.eu/img/menu-settings-ja-dark.png">
  <img src="https://sleepsteward.mach73.eu/img/menu-settings-ja-light.png" width="440"
       alt="メニューバーの下に開いたSleep Stewardのメニューと、その設定ウインドウ。メニューには、Claude CodeなどMacをスリープさせないものと、&quot;スリープ防止&quot;、&quot;今すぐスリープ&quot;、&quot;今すぐハイバネーション&quot;が表示されます。設定の&quot;一般&quot;タブでは、ディスプレイを接続していてもふたを閉じるとMacがスリープし、1時間後にハイバネーションに入ります。">
</picture>
</p>

<p align="center">
  <a href="#インストール">インストール</a> · <a href="docs/user-guide.md">ユーザガイド（英語）</a> ·
  <a href="#よくある質問">よくある質問</a> ·
  <a href="#機能に投票">機能に投票</a> ·
  <a href="#ライセンス">ライセンス</a>
</p>

## インストール

> **公式のダウンロード先**：このリポジトリの[リリース](https://github.com/ChanOJ/SleepSteward/releases)と、Homebrew用の[Sleep Steward tap](https://github.com/ChanOJ/homebrew-tap)だけです。どちらも署名され、公証を受けています。

### Homebrew

Homebrewは、自身のtap以外にあるcaskを、信頼するまで読み込みません：

```bash
brew trust --cask chanoj/tap/sleep-steward
```

```bash
brew install --cask chanoj/tap/sleep-steward
```

### ダウンロード

1. [最新のリリース](https://github.com/ChanOJ/SleepSteward/releases/latest)から`SleepSteward-<version>.dmg`をダウンロードします。
2. 任意：横にある`.sha256`ファイルもダウンロードし、ダウンロードしたファイルを確認します：

   ```bash
   cd ~/Downloads && shasum -a 256 -c SleepSteward-*.dmg.sha256
   ```

3. DMGを開き、**Sleep Steward**を**Applications**にドラッグします。DMGを取り出します。

自分でビルドするには、[Build from source](docs/building.md)（英語）を参照してください。

### 初回起動

1. "アプリケーション"フォルダからSleep Stewardを開きます。リリースは署名され公証を受けているので、macOSは通常どおり開きます。自分でビルドした場合は、[Opening an unsigned build](docs/building.md#opening-an-unsigned-build)（英語）を参照してください。
2. [バックグラウンドサービスを許可します](#バックグラウンドサービスを許可する)。
3. **ログイン時に開く**（**アプリ**タブ）をオンにします。Sleep Stewardはアプリの実行中にのみ動作します。

### バックグラウンドサービスを許可する

Macをハイバネーションさせるには管理者権限が必要なため、Sleep Stewardは小さなバックグラウンドサービスをインストールします。macOSがその承認を求めます。

1. 初回起動時に、Sleep Stewardがサービスを登録します。設定ウインドウに"システム設定での許可を待っています"と表示されます。
2. **システム設定を開く…**をクリックするか、**システム設定 > 一般 > ログイン項目と機能拡張**（macOS 14では**ログイン項目**）を開きます。
3. **アプリのバックグラウンドでのアクティビティ**（以前のmacOSでは**バックグラウンドでの実行を許可**）で、**Sleep Steward**のスイッチをオンにして（スイッチが青くなります）、管理者として認証します：

   <picture>
     <source media="(prefers-color-scheme: dark)" srcset="docs/images/allow-background-service-dark.png">
     <img src="docs/images/allow-background-service-light.png" width="444"
          alt="システム設定でオンにするSleep Stewardのスイッチ">
   </picture>

4. このときmacOSがSleep Stewardを終了することがあります。その場合は"アプリケーション"フォルダからもう一度開いてください。数秒で状態が更新されます。

## 主な機能

- **ふたとハイバネーション**：外部ディスプレイを接続していても、ふたを閉じたらスリープし、指定した時間が過ぎたらハイバネーションします。バッテリー駆動時には別の設定を使えます。
- **スリープ防止**：メニューバーから、指定した時間だけ、指定した時刻まで、またはオフにするまで。
- **AIエージェント**：Claude Code、Codex、Gemini CLI、Cursorなどのエージェントが作業している間、フックを使ってスリープを防ぎます。
- **作業中のアプリ**：選んだアプリやコマンドが作業している間、スリープを防ぎます。
- **ルール**：電源アダプタ、ディスプレイ、時刻に応じて動作を決めます。
- **安全**：ふたを閉じている間、温度、電源アダプタ、時間、バッテリーを監視します。
- **診断**：スリープの履歴、スリープレポート、Macのスリープを妨げているもの、状態チェック。

すべての設定は[ユーザガイド](docs/user-guide.md)（英語）で説明しています。[コマンドライン](docs/user-guide.md#command-line)の使い方と[アンインストール](docs/user-guide.md#uninstall)の方法も説明しています。コードの構成は[docs/architecture.md](docs/architecture.md)を、貢献するには[CONTRIBUTING.md](CONTRIBUTING.md)（英語）を参照してください。

## よくある質問

### 外部ディスプレイ接続中、ふたを閉じてもMacBookがスリープしないのはなぜですか？

MacBookを電源と外部ディスプレイに接続していると、ふたを閉じてもmacOSはMacをスリープさせません（クラムシェルモード）。システム設定には、これをオフにする項目はありません。Sleep Stewardを使うと、ふたを閉じたらすぐにMacをスリープさせることができます。

### ふたを閉じたままMacをスリープさせないようにするには？

Sleep Stewardメニューの**スリープ防止**で必要な時間を選ぶか、デスク環境向けのルールを追加するか、**ふたを閉じたら**を**macOSの動作に従う**にします。Macが非常に熱くなるか、バッテリー残量が少なくなると、保護機能がスリープ防止を終了します。

### スリープ中にMacBookのバッテリーが減るのはなぜですか？

スリープ中のMacはメモリへの給電を続け、ネットワークやメンテナンスのためにときどき復帰するので、数日でバッテリーがなくなります。ハイバネーションではメモリの内容がディスクに保存され、Macは電力を消費しなくなります。AppleシリコンのMacでは`pmset`の待機遅延の設定が効かないため、Sleep StewardがMacを自分でハイバネーションさせます。スリープしてから5分〜4時間の間で選んだ時間が経ったとき、またはバッテリー残量が少なくなったときにすぐハイバネーションします。

### Claude Code、Codex、Cursorの作業中にMacをスリープさせないようにするには？

設定で**AIエージェントの作業中はスリープしない**をオンにします。Sleep Stewardがエージェントにフックを追加し、いずれかが作業している間はふたを閉じていてもMacをスリープさせず、作業が終わったらスリープできるようにします。Claude Code、Codex、Gemini CLI、Antigravity、Cursor、GitHub Copilot CLI、Mistral Vibe、Kiro CLI向けのフックがあります。

### `caffeinate`や`pmset`を代わりに使えますか？

はい、どちらもmacOSに含まれています。`caffeinate`はコマンドの実行中にMacをスリープさせず、`pmset`はシステム全体のスリープ設定を変更します。Sleep Stewardは同じことをメニューバーから行い、作業が終わると自動で停止します。さらに、ふたを閉じたときの動作とハイバネーションにも対応し、アンインストール時には変更した設定を元に戻します。

### MacBook Air、MacBook Pro、デスクトップMacで使えますか？

はい。AppleシリコンまたはIntelプロセッサを搭載し、macOS 14 Sonoma以降を実行しているMacで使えます。Mac mini、iMac、Mac Studio、Mac Proにはふたがありませんが、スリープ防止は同じように使え、スリープ中のMacは選んだ時間が過ぎるとハイバネーションします。

ほかの質問と回答は[WebサイトのFAQ](https://sleepsteward.mach73.eu/ja/#faq)にあります。

## 機能に投票

次に何を作るかを一緒に決めてください。[Ideas](https://github.com/ChanOJ/SleepSteward/discussions/categories/ideas?discussions_q=is%3Aopen+sort%3Atop)で、使いたい機能の横にある矢印で投票できます（GitHubアカウントが必要です）。足りない機能があれば、そこに新しいアイデアを英語で投稿してください。問題やバグは[Issues](https://github.com/ChanOJ/SleepSteward/issues)（英語）へ、セキュリティの問題は非公開の報告（[SECURITY.md](SECURITY.md)）でお知らせください。アプリからも同じページを開けます：**情報 > 機能に投票**。

## ライセンス

MIT。[LICENSE](LICENSE)を参照してください。

AIエージェントの作業中にスリープを防ぐ機能は、Ishaan Chamoliの[clamshut](https://github.com/IshaanChamoli/clamshut)（MIT）のアイデアとルールを取り入れています。アップデートには[Sparkle](https://sparkle-project.org)（MIT）を使っています。詳しくは[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)を参照してください。
