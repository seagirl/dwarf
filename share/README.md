# <APP_NAME> プロジェクト

## ローカル開発環境

主にフロント開発者向けに Docker でローカル開発環境を立ち上げられるようにしました。

URL: [http://localhost:5000/](http://localhost:5000/)

\* 要 [Docker Desktop](https://www.docker.com/products/docker-desktop/)

### 初期設定

```
% cp .env.example .env
% docker compose up
```

### シークレット (.env)

パスワードやトークンなどのシークレットは Config に直書きせず、プロジェクトルートの `.env` から読みます。

- `.env.example` をコピーして `.env` を作り、値を埋める (`.env` は git 管理外)
- Config 側は `password => $self->secret` のように書く。ENV 名は `<APP_NAME_UC>_` + conf パスを `/` → `_` で繋いで大文字化したもの (例: `db/master/password` → `<APP_NAME_UC>_DB_MASTER_PASSWORD`)
- 現在の Config から `.env` の内容を出す: `app/script/export_env.pl [--keys ConfigName] [ConfigName]`
- `.env.example` を作り直す: `app/script/export_env.pl --template`
- 既存の Config を `secret()` 形式に書き換える: `app/script/migrate_config.pl [--dry-run] ConfigName`

### 更新

```
% docker compose down --rmi all
% docker compose up -d --force-recreate --build
```

### マウントポイント

以下はホストマシンのディレクトリをマウントするため、ファイル更新時に毎回 `docker compose down` 及び `up` し直す必要はありません。

- app/lib
- app/tmpl
- app/t
- app/script
- app/sql
- htdocs

### ログの確認方法

`docker compose up` に `-d` を付けるとバックグラウンドでの実行になる。その場合、ログの確認は以下で行える。

```
% docker compose logs -f
```
