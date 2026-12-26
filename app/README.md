# Nudge for Android

| Folder | What it holds |
| --- | --- |
| `lib/core` | keys, encryption, connection, saved chats, updates |
| `lib/chats` | chat list, chats, themes, hidden chats |
| `lib/stickers`, `lib/emoji` | illustrated sticker catalog, emoji artwork and legacy sticker rendering |
| `lib/splash`, `lib/profile` | first start, login, Profile |
| `tool` | release build, sounds, and pictures of the screens |

## Release build

Put these in `../signing-keys/`, which Git ignores:

- `key.properties` with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`, and the keystore it names
- `nudge-updates.pem` and `nudge-updates.pub`, an Ed25519 key that signs updates. The `.pub` file is the public key in hex

Set your own `applicationId` in `android/app/build.gradle.kts`, then:

```sh
HOST=chat.example.com tool/build-release.sh 1 1.0.0
```

The first number must go up by one every time. Keep a copy of the keys somewhere else: without them nobody can be updated.
