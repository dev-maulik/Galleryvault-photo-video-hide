# Security Design — Gallery Vault: HiddenBox

## 1. Security Principles
1. **Zero Plaintext Secrets**: PINs and encryption keys are never stored in plaintext, `SharedPreferences`, logs, or Remote Config.
2. **Hardware-Backed Key Protection**: Master encryption keys are protected using **Android Keystore** (`minSdk = 24`).
3. **Authenticated Encryption**: All private photos, videos, documents, and generated thumbnails are encrypted with **AES-256-GCM** using a unique random 96-bit nonce per file/operation.
4. **No Backdoors**: There is no secret master password or hidden recovery backdoor. Losing the user PIN/recovery key makes encrypted vault media unrecoverable.
5. **Scope Isolation**: Primary Vault and Decoy Vault use separate credential metadata and storage scopes.
6. **Data Safety First**: Original device files are never deleted automatically during hide operations—only after encryption verification and explicit user confirmation.

## 2. Key Derivation & Storage Architecture (Implemented in Phases 3–5)
- **User PIN**: 6-digit PIN processed through a memory-hard KDF (Argon2id / scrypt) with a unique 128-bit random salt.
- **Data Encryption Key (DEK)**: Cryptographically random 256-bit key generated on-device, wrapped with the Keystore-protected Key Encryption Key (KEK) / PIN-derived key.
- **Android Backup Disabled**: `android:allowBackup="false"` is configured in `AndroidManifest.xml` so Android Auto Backup never copies local database or preference files to external cloud storage.

## 3. Screen & Process Protection
- `FLAG_SECURE` support on sensitive vault/PIN screens to block screenshots, screen recording, and recent-apps thumbnail previews.
- Auto-lock on backgrounding, screen-off, configurable inactivity timeout, and optional face-down gesture.
- Progressive lockout after repeated failed PIN attempts, with optional opt-in front-camera intruder logging.
