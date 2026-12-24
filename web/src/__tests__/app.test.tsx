import { render, screen, fireEvent, waitFor, act } from '@testing-library/react';
import { describe, expect, it, beforeEach, afterEach, vi } from 'vitest';
import App from '../App';

describe('Bridge V2 Mobile Web PWA 5-tab UI', () => {
  beforeEach(() => {
    localStorage.clear();
    window.history.replaceState({}, '', '/');
  });

  afterEach(() => {
    vi.useRealTimers();
    vi.restoreAllMocks();
  });

  it('renders all 5 Vietnamese tabs and opens pairing modal cleanly', () => {
    render(<App />);
    expect(screen.getByRole('button', { name: /Tương tác/i })).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /Quy trình/i })).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /Đặc vụ/i })).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /Thành phẩm/i })).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /Cài đặt/i })).toBeInTheDocument();

    // Unpaired card visible in Tương tác
    expect(screen.getByText(/Chưa ghép nối với Bridge PC/i)).toBeInTheDocument();

    // Open pairing modal (defaults to Fixed Password Login tab supporting FaceID/Keychain)
    fireEvent.click(screen.getByRole('button', { name: /^Ghép nối$/i }));
    expect(screen.getByText(/Kết nối với Bridge V2 PC/i)).toBeInTheDocument();
    expect(screen.getByLabelText(/Mã định danh PC/i)).toBeInTheDocument();
    expect(screen.getByLabelText(/Mật khẩu cố định/i)).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /Đăng nhập ngay/i })).toBeInTheDocument();

    // QR fallback tab remains available
    fireEvent.click(screen.getByRole('button', { name: /Quét QR/i }));
    expect(screen.getByText(/Chụp \/ Chọn ảnh mã QR/i)).toBeInTheDocument();

    // Switch through all tabs cleanly
    fireEvent.click(screen.getByRole('button', { name: /Đóng/i }));
    fireEvent.click(screen.getByRole('button', { name: /Quy trình/i }));
    expect(screen.getByRole('heading', { name: 'Quy trình' })).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: /Đặc vụ/i }));
    expect(screen.getByRole('heading', { name: 'Đặc vụ' })).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: /Thành phẩm/i }));
    expect(screen.getByRole('heading', { name: 'Thành phẩm' })).toBeInTheDocument();

    fireEvent.click(screen.getByRole('button', { name: /Cài đặt/i }));
    expect(screen.getByRole('heading', { name: 'Cài đặt' })).toBeInTheDocument();
  });

  it('handles ?page=1 deep-link to open Workflows tab directly', () => {
    window.history.replaceState({}, '', '/?page=1');
    render(<App />);
    expect(screen.getByRole('heading', { name: 'Quy trình' })).toBeInTheDocument();
  });

  it('delivers async agent replies via /api/v1/sync even with stale cached domain_revisions and silent WS', async () => {
    localStorage.setItem(
      'bridge_pwa_endpoint_v1',
      JSON.stringify({
        host: '127.0.0.1',
        port: 47821,
        token: 'tok-test',
        deviceId: 'dev-test',
        pcName: 'PC-Test',
        ntfyServer: 'https://ntfy.sh',
        ntfyTopic: '',
        serverBootId: 'boot_same',
        mode: 'tailscale',
        scheme: 'http',
      }),
    );
    // Simulate stale higher local domain_revisions cached from a previous session
    localStorage.setItem(
      'bridge_pwa_snapshot_v1',
      JSON.stringify({
        server_boot_id: 'boot_same',
        seq_id: 1,
        domain_revisions: { workflow: 9, chat: 9, grants: 9, artifacts: 9, commit: 9, quality: 9 },
        group_messages: [],
        slots: [],
      }),
    );

    const fetchMock = vi.fn().mockImplementation(async () => ({
      ok: true,
      status: 200,
      headers: new Headers({ 'content-type': 'application/json' }),
      json: async () => ({
        ok: true,
        server_boot_id: 'boot_same',
        seq_id: 4,
        up_to_date: false,
        events: [],
        state: {
          server_boot_id: 'boot_same',
          seq_id: 4,
          domain_revisions: { workflow: 1, chat: 2, grants: 1, artifacts: 1, commit: 1, quality: 0 },
          group_messages: [
            {
              id: 1,
              message_uid: 'm-user-1',
              translation_key: 'msg:codex:m-user-1',
              slot_id: 'codex',
              sender_kind: 'you',
              author: 'Bạn',
              model_badge: '',
              meta: '',
              body: 'Xin chào Codex',
              translated_vi: '',
              is_translating: false,
              translation_error: '',
              status: 'completed',
              status_text: '',
              streaming: false,
              created_at_ms: 1000,
            },
            {
              id: 2,
              message_uid: 'm-agent-1',
              translation_key: 'msg:codex:m-agent-1',
              slot_id: 'codex',
              sender_kind: 'agent',
              author: 'Codex',
              model_badge: 'gpt-5',
              meta: '',
              body: 'PHAN_HOI_TU_PC_THANH_CONG_8899',
              translated_vi: '',
              is_translating: false,
              translation_error: '',
              status: 'completed',
              status_text: '',
              streaming: false,
              created_at_ms: 2000,
            },
          ],
          slots: [],
        },
      }),
    }));
    vi.stubGlobal('fetch', fetchMock);

    render(<App />);
    fireEvent.click(screen.getByText(/Kênh Chung/i));

    await waitFor(() => {
      expect(screen.getByText(/PHAN_HOI_TU_PC_THANH_CONG_8899/i)).toBeInTheDocument();
    });
    expect(screen.getByText(/Xin chào Codex/i)).toBeInTheDocument();

    // Regression guard: agent message card must have `shrink-0` and must NOT use `overflow-hidden`
    // so iOS Safari/WebKit never squashes replies to a 2px border line inside `flex-col` scroll views.
    const agentCard = screen.getByTestId('agent-message-card');
    expect(agentCard.className).toContain('shrink-0');
    expect(agentCard.className).not.toContain('overflow-hidden');
  });

  it('supports expanding truncated older messages via read_full_message and collapsing them back cleanly', async () => {
    localStorage.setItem(
      'bridge_pwa_endpoint_v1',
      JSON.stringify({
        host: '127.0.0.1',
        port: 47821,
        token: 'tok-test',
        deviceId: 'dev-test',
        pcName: 'PC-Test',
        ntfyServer: 'https://ntfy.sh',
        ntfyTopic: '',
        serverBootId: 'boot_col',
        mode: 'tailscale',
        scheme: 'http',
      }),
    );

    const fullTail = 'NOI_DUNG_CUOI_DAY_DU_776655';
    const longYouBody = `Yeu cau dai ${'Chi tiet yeu cau nguoi dung '.repeat(30)} USER_TAIL_112233`;
    const fetchMock = vi.fn().mockImplementation(async (url: string, init?: RequestInit) => {
      if (url.includes('/api/v1/command') && init?.body) {
        const parsed = JSON.parse(String(init.body));
        if (parsed.action === 'read_full_message') {
          return {
            ok: true,
            status: 200,
            headers: new Headers({ 'content-type': 'application/json' }),
            json: async () => ({
              ok: true,
              message: 'ok',
              server_boot_id: 'boot_col',
              seq_id: 2,
              data: {
                message_uid: 'old-agent-1',
                body: `Phan mo dau ngan\n${'Dong bao cao '.repeat(40)}\n${fullTail}`,
                translated_vi: '',
              },
            }),
          };
        }
      }
      return {
        ok: true,
        status: 200,
        headers: new Headers({ 'content-type': 'application/json' }),
        json: async () => ({
          ok: true,
          server_boot_id: 'boot_col',
          seq_id: 2,
          up_to_date: false,
          events: [],
          state: {
            server_boot_id: 'boot_col',
            seq_id: 2,
            domain_revisions: { chat: 1, workflow: 1 },
            group_history_has_more: true,
            group_messages: [
              {
                id: 10,
                message_uid: 'old-agent-1',
                translation_key: 'msg:codex:old-agent-1',
                slot_id: 'codex',
                sender_kind: 'agent',
                author: 'Codex',
                model_badge: 'gpt-5',
                meta: '',
                body: 'Phan mo dau ngan',
                body_truncated: true,
                full_body_bytes: 4096,
                translated_vi: '',
                is_translating: false,
                translation_error: '',
                status: 'completed',
                status_text: '',
                streaming: false,
                created_at_ms: 1000,
              },
              {
                id: 11,
                message_uid: 'old-you-1',
                translation_key: 'msg:codex:old-you-1',
                slot_id: 'codex',
                sender_kind: 'you',
                author: 'Bạn',
                model_badge: '',
                meta: '',
                body: longYouBody,
                body_truncated: false,
                translated_vi: '',
                is_translating: false,
                translation_error: '',
                status: 'completed',
                status_text: '',
                streaming: false,
                created_at_ms: 1500,
              },
              { id: 12, message_uid: 'm2', translation_key: 'msg:codex:m2', slot_id: 'codex', sender_kind: 'agent', author: 'Codex', model_badge: '', meta: '', body: 'm2', translated_vi: '', is_translating: false, translation_error: '', status: 'completed', status_text: '', streaming: false, created_at_ms: 2000 },
              { id: 13, message_uid: 'm3', translation_key: 'msg:codex:m3', slot_id: 'codex', sender_kind: 'agent', author: 'Codex', model_badge: '', meta: '', body: 'm3', translated_vi: '', is_translating: false, translation_error: '', status: 'completed', status_text: '', streaming: false, created_at_ms: 3000 },
              { id: 14, message_uid: 'm4', translation_key: 'msg:codex:m4', slot_id: 'codex', sender_kind: 'agent', author: 'Codex', model_badge: '', meta: '', body: 'm4', translated_vi: '', is_translating: false, translation_error: '', status: 'completed', status_text: '', streaming: false, created_at_ms: 4000 },
              { id: 15, message_uid: 'm5', translation_key: 'msg:codex:m5', slot_id: 'codex', sender_kind: 'agent', author: 'Codex', model_badge: '', meta: '', body: 'm5', translated_vi: '', is_translating: false, translation_error: '', status: 'completed', status_text: '', streaming: false, created_at_ms: 5000 },
            ],
            slots: [],
          },
        }),
      };
    });
    vi.stubGlobal('fetch', fetchMock);

    render(<App />);
    fireEvent.click(screen.getByText(/Kênh Chung/i));

    // Group chat shows "↑ Tải thêm tin nhắn cũ"
    await waitFor(() => {
      expect(screen.getByRole('button', { name: /Tải thêm tin nhắn cũ/i })).toBeInTheDocument();
    });

    // Older truncated agent reply shows expand button
    const expandAgentBtn = screen.getByRole('button', { name: /Xem đầy đủ nội dung \(4 KB\)/i });
    expect(screen.queryByText(new RegExp(fullTail))).not.toBeInTheDocument();

    await act(async () => {
      fireEvent.click(expandAgentBtn);
    });

    // After fetch, full tail is visible AND Collapse button is shown
    await waitFor(() => {
      expect(screen.getByText(new RegExp(fullTail))).toBeInTheDocument();
    });
    const collapseAgentBtn = screen.getByRole('button', { name: /Thu gọn nội dung/i });
    fireEvent.click(collapseAgentBtn);
    expect(screen.getByRole('button', { name: /Xem đầy đủ nội dung/i })).toBeInTheDocument();

    // Long older "you" bubble supports Expand -> Collapse too
    const expandYouBtn = screen.getByRole('button', { name: /^Xem đầy đủ ▾$/i });
    fireEvent.click(expandYouBtn);
    const collapseYouBtn = screen.getByRole('button', { name: /^Thu gọn ▴$/i });
    expect(collapseYouBtn).toBeInTheDocument();
    fireEvent.click(collapseYouBtn);
    expect(screen.getByRole('button', { name: /^Xem đầy đủ ▾$/i })).toBeInTheDocument();
  });
});
