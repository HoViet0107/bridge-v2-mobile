import { describe, expect, it } from 'vitest';
import {
  decryptDiscoveryRecord,
  encryptDiscoveryRecord,
  hmacSha256Raw,
  isSafeTunnelHost,
  parsePairingInput,
  sha256Bytes,
  bytesToHex,
  deriveWebPasswordKeys,
} from '../core/btun1';
import {
  classifyNotification,
  DEFAULT_NOTIF_PREFS,
  ingestSyncEvents,
  reconcileNotifications,
} from '../core/notificationStore';
import { EMPTY_STATE, normalizeState } from '../core/types';

describe('BTUN1 crypto & pairing URI parser', () => {
  it('computes standard SHA-256 and RFC 2104 HMAC-SHA256 vectors', () => {
    const enc = new TextEncoder();
    expect(bytesToHex(sha256Bytes(enc.encode('abc')))).toBe(
      'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    );
    expect(bytesToHex(hmacSha256Raw(enc.encode('key'), enc.encode('The quick brown fox jumps over the lazy dog')))).toBe(
      'f7bc83f430538424b13298e6aa6fb143ef4d59a14946175997479dbc2d1a3cd8',
    );
  });

  it('roundtrips BTUN1 envelope and rejects tampered HMAC or unsafe host', () => {
    const key = 'tk_test_1234567890abcdef';
    const rec = {
      v: 1,
      host: 'sunny-river-demo.trycloudflare.com',
      scheme: 'https',
      port: 443,
      ts: 1798000000000,
      boot: 'boot_demo01',
    };
    const env = encryptDiscoveryRecord(key, rec, '00112233445566778899aabbccddeeff');
    expect(env.startsWith('BTUN1.00112233445566778899aabbccddeeff.')).toBe(true);
    expect(decryptDiscoveryRecord(key, env)).toEqual(rec);

    // Wrong key rejected
    expect(decryptDiscoveryRecord('tk_wrong_key_1234567890', env)).toBeNull();

    // Tampered tag rejected
    const badTag = env.slice(0, -1) + (env.endsWith('0') ? '1' : '0');
    expect(decryptDiscoveryRecord(key, badTag)).toBeNull();

    // Unsafe hostname rejected
    const badHostEnv = encryptDiscoveryRecord(
      key,
      { ...rec, host: 'api.trycloudflare.com' },
      '00112233445566778899aabbccddeeff',
    );
    expect(decryptDiscoveryRecord(key, badHostEnv)).toBeNull();
    expect(isSafeTunnelHost('api.trycloudflare.com')).toBe(false);
    expect(isSafeTunnelHost('evil..trycloudflare.com')).toBe(false);
    expect(isSafeTunnelHost('sunny-river-demo.trycloudflare.com')).toBe(true);
  });

  it('parses Cloudflare and Tailscale bridgemobile://pair URIs and JSON', () => {
    const cf = parsePairingInput(
      'bridgemobile://pair?m=cf&host=warm-cloud.trycloudflare.com&port=443&nonce=abc123&pin=456-789&pc=MyPC&tk=tk_abcdef1234567890',
    );
    expect(cf).toEqual({
      host: 'warm-cloud.trycloudflare.com',
      port: 443,
      nonce: 'abc123',
      pin: '456789',
      pcName: 'MyPC',
      mode: 'cloudflare',
      scheme: 'https',
      tunnelKey: 'tk_abcdef1234567890',
    });

    const ts = parsePairingInput('bridgemobile://pair?host=100.88.12.34&port=47821&nonce=n1&pin=112233&pc=Desk');
    expect(ts?.mode).toBe('tailscale');
    expect(ts?.scheme).toBe('http');
    expect(ts?.port).toBe(47821);
    expect(ts?.pin).toBe('112233');

    const json = parsePairingInput(JSON.stringify({ host: 'warm-cloud.trycloudflare.com', pin: '654321', tk: 'tk_1234567890abcdef' }));
    expect(json?.mode).toBe('cloudflare');
    expect(json?.tunnelKey).toBe('tk_1234567890abcdef');

    expect(parsePairingInput('not a pairing code')).toBeNull();
  });

  it('derives deterministic PBKDF2-HMAC-SHA256 web login keys and handles wrapped URLs', async () => {
    const derived = await deriveWebPasswordKeys('MSI-Test', 'MatKhau@12345');
    expect(derived.pcId).toBe('msi-test');
    expect(derived.passTopic).toBe('bv2p_34dc1893db51a8b1686d27e6');
    expect(derived.passBtunKey).toBe('b37c0a4a6b109e67f89b7efa45d8f8d68e9198ffeee16330');
    expect(derived.passAuthProof).toBe('8cae67a5c9e5dbb1269531f36de01ec5c2206c91a035f8ec3ac84543f1d54c05');

    const wrapped = parsePairingInput(
      'https://hoviet0107.github.io/bridge-v2-mobile/#pair=' +
        encodeURIComponent(
          'bridgemobile://pair?m=cf&host=warm-cloud.trycloudflare.com&port=443&nonce=n1&pin=123456&pc=PC&tk=tk_abcdef1234567890',
        ),
    );
    expect(wrapped?.host).toBe('warm-cloud.trycloudflare.com');
    expect(wrapped?.pin).toBe('123456');
  });
});

describe('Notification classification, silent progress & PC reconciliation', () => {
  it('keeps autonomous Flowcard progress silent N1 with zero banner popup', () => {
    const cls = classifyNotification({
      title: 'Bước 2 hoàn tất',
      body: 'Đang chuyển sang bước 3',
      tone: 'blue',
      targetPage: 1,
      targetTaskId: 'TASK-01',
      targetPlanUid: '',
      allowSoundAndLockscreen: false,
    });
    expect(cls.level).toBe('N1');
    expect(cls.isActionable).toBe(false);

    const res = ingestSyncEvents({
      currentItems: [],
      events: [
        {
          seq_id: 5,
          timestamp_ms: Date.now(),
          kind: 'notification',
          summary: 'Bước 2 hoàn tất',
          tone: 'blue',
          title: 'Bước 2 hoàn tất',
          body: 'Đang chạy bước 3',
          target_page: 1,
          target_slot: -1,
          target_task_id: 'TASK-01',
          allow_sound_and_lockscreen: false,
        },
      ],
      baselineSeq: 1,
      lastIngestedSeq: 1,
      prefs: DEFAULT_NOTIF_PREFS,
      masterEnabled: true,
      activeTab: 0,
      activeChannel: 'group',
      viewedWorkflowId: '',
    });
    expect(res.items.length).toBe(1);
    expect(res.banners.length).toBe(0);
  });

  it('pops banner for blocked/approval alerts and reconciles when resolved on PC', () => {
    const res = ingestSyncEvents({
      currentItems: [],
      events: [
        {
          seq_id: 10,
          timestamp_ms: Date.now(),
          kind: 'notification',
          summary: 'Quy trình 23/12 · block',
          tone: 'amber',
          title: 'Quy trình 23/12 · block',
          body: 'Cần duyệt phạm vi tệp',
          target_page: 1,
          target_slot: -1,
          target_task_id: 'TASK-BLOCK',
          target_plan_uid: 'PLAN-99',
          allow_sound_and_lockscreen: true,
        },
      ],
      baselineSeq: 5,
      lastIngestedSeq: 5,
      prefs: DEFAULT_NOTIF_PREFS,
      masterEnabled: true,
      activeTab: 2,
      activeChannel: 'group',
      viewedWorkflowId: '',
    });
    expect(res.banners.length).toBe(1);
    expect(res.items[0].resolution).toBe('pendingAction');

    const updatedState = normalizeState({
      ...EMPTY_STATE,
      group_messages: [
        {
          id: 1,
          message_uid: 'm1',
          translation_key: 'msg:m1',
          slot_id: 'codex',
          sender_kind: 'agent',
          author: 'Codex',
          model_badge: 'gpt',
          meta: '',
          body: 'Plan',
          translated_vi: '',
          is_translating: false,
          translation_error: '',
          status: 'completed',
          status_text: '',
          streaming: false,
          created_at_ms: 1,
          plan_card: {
            plan_uid: 'PLAN-99',
            title: 'Test Plan',
            objective: 'Obj',
            target_paths: ['src/a.ts'],
            executor_slot: 'neon',
            verifier_slot: 'carbon',
            steps_summary: ['S1'],
            is_valid: true,
            validation_warning: '',
            linked_task_id: 'TASK-BLOCK',
            is_approving: false,
            raw_plan_markdown: '',
          },
        },
      ],
    });
    const rec = reconcileNotifications(res.items, updatedState);
    expect(rec.changed).toBe(true);
    expect(rec.items[0].resolution).toBe('resolvedOnPC');
  });

  it('never injects synthetic domain_revisions=1 that could reject unbumped PC updates', () => {
    expect(EMPTY_STATE.domain_revisions).toEqual({});
    expect(EMPTY_STATE.group_history_has_more).toBe(false);

    const norm = normalizeState({
      seq_id: 5,
      server_boot_id: 'boot_1',
      domain_revisions: { chat: 2, workflow: 1 },
      group_history_has_more: true,
    });
    expect(norm.domain_revisions).toEqual({ chat: 2, workflow: 1 });
    expect(norm.domain_revisions.quality).toBeUndefined();
    expect(norm.group_history_has_more).toBe(true);
  });
});
