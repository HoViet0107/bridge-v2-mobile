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

  it('prevents StepFlowcard footer overlap, uses textarea for commit message, and handles HG-06 gracefully in PermissionChecklistSheet', async () => {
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
        serverBootId: 'boot_wf',
        mode: 'tailscale',
        scheme: 'http',
      }),
    );

    const calledActions: Array<{ action: string; payload: Record<string, unknown> }> = [];
    const wfState = {
      server_boot_id: 'boot_wf',
      seq_id: 3,
      domain_revisions: { workflow: 2, chat: 1 },
      workflows: {
        active_task_id: 'TASK-S4',
        workflow_group_title: 'Đóng gói và nghiệm thu bản Windows giao khách',
        created_at_full_label: '24/12/2026 08:01',
        active_task_state_label: 'Cần bạn xử lý',
        active_task_state_tone: 'amber',
        total_steps: 2,
        passed_steps_count: 1,
        attention_steps_count: 1,
        pending_steps_count: 0,
        control_state: 'idle',
        execution_mode: 'selected_task',
        tasks: [
          {
            task_id: 'TASK-S4',
            title: 'Đóng gói và nghiệm thu bản Windows giao khách',
            objective: 'Kiểm thử và đóng gói',
            state: 'blocked',
            state_label: 'Cần bạn xử lý',
            state_tone: 'amber',
            target_paths: ['scripts/a.mjs'],
            total_steps: 2,
            completed_steps: 1,
            user_accepted: false,
            created_at: '2026-12-24T08:01:00Z',
            created_at_full_label: '24/12/2026 08:01',
          },
        ],
        original_steps: [
          {
            step_number: 3,
            task_id: 'TASK-S3',
            title: 'Cập nhật tài nguyên build',
            objective: 'Chuẩn bị tệp build',
            status_kind: 'passed',
            status_label: 'Đã xong',
            status_tone: 'green',
            counts_as_passed: true,
            needs_attention: false,
            needs_reverify: false,
            needs_reassessment: false,
            blocker_case: '',
            target_paths: ['package.json', 'src/main/ai/installer.ts', 'src/main/audio/worker.py'],
            turns: [
              {
                turn_id: 't1',
                operation_id: 'OP-1',
                task_id: 'TASK-S3',
                attempt_index: 1,
                sequence_order: 1,
                kind: 'exec',
                action_label: 'Thực thi',
                slot_id: 'neon',
                slot_name: 'Neon',
                time_label: '08:40',
                outcome_kind: 'passed',
                outcome_label: 'Đạt',
                outcome_tone: 'green',
                headline: 'Hoàn tất',
                summary_line: 'OK',
                has_report: false,
                report_text: '',
              },
            ],
            attachments: [],
            commit_suggestion: {
              scope_label: 'TASK-S3',
              commit_message: 'feat(TASK-S3 · bước 3/4): cập nhật tài nguyên đóng gói',
              designated_files: ['package.json', 'src/main/ai/installer.ts'],
              excluded_junk_count: 0,
              luna_available: true,
              committed_hash: '',
              commit_error: '',
            },
          },
          {
            step_number: 4,
            task_id: 'TASK-S4',
            title: 'Đóng gói và nghiệm thu bản Windows giao khách',
            objective: 'Chạy kiểm thử cuối',
            status_kind: 'needs_attention',
            status_label: 'Chờ duyệt thêm 1 tệp',
            status_tone: 'amber',
            counts_as_passed: false,
            needs_attention: true,
            needs_reverify: false,
            needs_reassessment: false,
            blocker_case: 'permission',
            issue_headline: 'Chờ duyệt thêm 1 tệp',
            impact_summary: 'Đề nghị thêm 1 tệp vào phạm vi hiện tại.',
            target_paths: ['a.ts', 'b.ts', 'c.ts', 'd.ts', 'e.ts'],
            turns: [
              {
                turn_id: 't2',
                operation_id: 'OP-2',
                task_id: 'TASK-S4',
                attempt_index: 1,
                sequence_order: 1,
                kind: 'verify',
                action_label: 'Kiểm chứng',
                slot_id: 'carbon',
                slot_name: 'Carbon',
                time_label: '08:59',
                outcome_kind: 'blocked',
                outcome_label: 'Bị chặn',
                outcome_tone: 'amber',
                headline: 'Cần mở rộng phạm vi',
                summary_line: 'Thiếu 1 tệp test',
                has_report: false,
                report_text: '',
              },
            ],
            attachments: [],
            pending_permission_items: [
              {
                item_id: 'p1',
                kind: 'scope_file',
                title: 'scripts/check-windows-package-resources.test.mjs',
                actor_label: 'Carbon',
                reason_vi: 'Cần sửa tệp kiểm thử tài nguyên Windows để khớp bản đóng gói.',
                selected_by_default: true,
              },
            ],
            scope_expansion: {
              approval_id: 'ap-1',
              status: 'pending',
              status_label: 'Chờ duyệt thêm 1 tệp',
              status_tone: 'amber',
              current_paths: ['a.ts'],
              proposed_add_paths: ['scripts/check-windows-package-resources.test.mjs'],
              after_paths: ['a.ts', 'scripts/check-windows-package-resources.test.mjs'],
              saved_paths: [],
              can_approve_da3: true,
              can_run_repair_step: false,
            },
          },
        ],
      },
      slots: [],
    };

    const fetchMock = vi.fn().mockImplementation(async (url: string, init?: RequestInit) => {
      if (url.includes('/api/v1/command') && init?.body) {
        const parsed = JSON.parse(String(init.body));
        calledActions.push({ action: parsed.action, payload: parsed.payload });
        if (parsed.action === 'streamlined_decide_permission_items') {
          return {
            ok: false,
            status: 200,
            headers: new Headers({ 'content-type': 'application/json' }),
            json: async () => ({
              ok: false,
              error:
                "HG-06: Phạm vi mở rộng của 'TASK-S4' đã được lưu — đang chờ người dùng chủ động bấm 'Chạy bước sửa'.",
              server_boot_id: 'boot_wf',
              seq_id: 3,
            }),
          };
        }
        if (parsed.action === 'streamlined_approve_continue') {
          return {
            ok: true,
            status: 200,
            headers: new Headers({ 'content-type': 'application/json' }),
            json: async () => ({
              ok: true,
              message: 'Đã cấp quyền (6 tệp) và chạy tiếp bước (OP-FIX-1).',
              server_boot_id: 'boot_wf',
              seq_id: 4,
              state: {
                ...wfState,
                seq_id: 4,
                workflows: {
                  ...wfState.workflows,
                  original_steps: [
                    wfState.workflows.original_steps[0],
                    {
                      ...wfState.workflows.original_steps[1],
                      blocker_case: 'scope_saved_ready',
                      status_label: 'Đã lưu phạm vi · 6 tệp',
                      pending_permission_items: [],
                      scope_expansion: {
                        ...wfState.workflows.original_steps[1].scope_expansion,
                        status: 'approved',
                        can_run_repair_step: true,
                        saved_paths: ['scripts/check-windows-package-resources.test.mjs'],
                      },
                    },
                  ],
                },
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
          server_boot_id: 'boot_wf',
          seq_id: 3,
          up_to_date: false,
          events: [],
          state: wfState,
        }),
      };
    });
    vi.stubGlobal('fetch', fetchMock);
    // Node 22 provides built-in WebSocket; stub it so jsdom does not hit ECONNREFUSED on 127.0.0.1:47821
    // and flip connectionBadge to 'reconnecting' mid-test on Linux CI.
    class FakeWebSocket {
      static OPEN = 1;
      readyState = 1;
      onopen: (() => void) | null = null;
      onmessage: ((ev: { data: string }) => void) | null = null;
      onclose: (() => void) | null = null;
      onerror: (() => void) | null = null;
      send() {}
      close() {}
    }
    vi.stubGlobal('WebSocket', FakeWebSocket);

    window.history.replaceState({}, '', '/?page=1');
    render(<App />);
    await waitFor(() => {
      expect(screen.getByText(/Xem các bước ›/i)).toBeInTheDocument();
    });
    fireEvent.click(screen.getByText(/Xem các bước ›/i));

    // Footer uses flex-wrap so buttons never overlap on narrow iPhone viewports
    const footer = screen.getByTestId('step-footer-TASK-S4');
    expect(footer.className).toContain('flex-wrap');

    // Commit message uses multiline textarea instead of clipped single-line input
    const commitInput = screen.getByPlaceholderText('Nội dung commit...');
    expect(commitInput.tagName).toBe('TEXTAREA');

    // Open PermissionChecklistSheet and tap primary approve button
    const openPermBtn = screen.getByRole('button', { name: /Xem yêu cầu & Xử lý quyền \(1\)/i });
    await waitFor(() => expect(openPermBtn).not.toBeDisabled());
    fireEvent.click(openPermBtn);
    expect(screen.getByText(/Yêu cầu quyền đang chờ/i)).toBeInTheDocument();

    await act(async () => {
      fireEvent.click(screen.getByRole('button', { name: /Cho phép & Chạy tiếp/i }));
    });

    // HG-06 error from older PC must NOT leave sheet stuck open, must NOT show raw HG-06 toast,
    // and must auto-chain streamlined_approve_continue -> showing top toast cleanly above sheets
    await waitFor(() => {
      expect(screen.queryByText(/Yêu cầu quyền đang chờ/i)).not.toBeInTheDocument();
      expect(calledActions.map((c) => c.action)).toContain('streamlined_approve_continue');
    });

    expect(screen.queryByText(/HG-06/)).not.toBeInTheDocument();
    const topToast = screen.getByTestId('app-top-toast');
    expect(topToast.parentElement?.className).toContain('top-[calc(var(--safe-top)+56px)]');
    expect(topToast.parentElement?.className).toContain('z-[70]');

    // Approved scope expansion card renders dedicated ready state + primary button instead of verification_failed
    expect(screen.getByText(/Đã lưu phạm vi tệp bổ sung/i)).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /Chạy tiếp bước này/i })).toBeInTheDocument();

    // PlanAdjustmentSheet allows empty-text auto-analysis submit and lists locked completed steps
    fireEvent.click(screen.getAllByRole('button', { name: /^Điều chỉnh kế hoạch$/i })[0]);
    await waitFor(() => {
      expect(screen.getByText(/Các bước đã đạt — khóa cứng 100%/i)).toBeInTheDocument();
    });
    const submitAdjustBtn = screen.getByRole('button', { name: /Nhờ Codex lập lộ trình điều chỉnh/i });
    expect(submitAdjustBtn).not.toBeDisabled();
    await act(async () => {
      fireEvent.click(submitAdjustBtn);
    });
    await waitFor(() => {
      expect(calledActions.map((c) => c.action)).toContain('streamlined_request_plan_adjustment');
    });
  });

  it('renders Style 3B file reference drawer, wide table modal, and verdict callout cleanly', async () => {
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
        serverBootId: 'boot_3b',
        mode: 'tailscale',
        scheme: 'http',
      }),
    );

    const style3bMarkdown = [
      'VERDICT: FAIL — Cần cập nhật assertion cho preload test.',
      'Đã kiểm tra 94/95 passed trong [index.test.ts](file:///C:/repo/src/preload/index.test.ts#L60).',
      '',
      '| Cột A | Cột B | Cột C |',
      '| --- | --- | --- |',
      '| a1 | b1 | c1 |',
    ].join('\n');

    vi.stubGlobal(
      'fetch',
      vi.fn().mockImplementation(async () => ({
        ok: true,
        status: 200,
        headers: new Headers({ 'content-type': 'application/json' }),
        json: async () => ({
          ok: true,
          server_boot_id: 'boot_3b',
          seq_id: 2,
          up_to_date: false,
          events: [],
          state: {
            server_boot_id: 'boot_3b',
            seq_id: 2,
            domain_revisions: { chat: 1, workflow: 1 },
            group_messages: [
              {
                id: 1,
                message_uid: 'm-3b',
                translation_key: 'msg:carbon:m-3b',
                slot_id: 'carbon',
                sender_kind: 'agent',
                author: 'Carbon',
                model_badge: 'gemini-3.1-pro',
                meta: '',
                body: style3bMarkdown,
                translated_vi: '',
                is_translating: false,
                translation_error: '',
                status: 'completed',
                status_text: '',
                streaming: false,
                created_at_ms: 1000,
              },
            ],
            slots: [],
          },
        }),
      })),
    );

    render(<App />);
    fireEvent.click(screen.getByText(/Kênh Chung/i));

    await waitFor(() => {
      expect(screen.getByText(/VERDICT: FAIL/i)).toBeInTheDocument();
    });
    expect(screen.getAllByText(/94\/95 passed/i).length).toBeGreaterThanOrEqual(2);
    expect(screen.getByText(/Tệp dẫn chiếu trong nội dung \(1\)/i)).toBeInTheDocument();
    expect(screen.getByText(/Yêu cầu từ FAIL:/i)).toBeInTheDocument();
    expect(screen.getByText(/L60/i)).toBeInTheDocument();

    // Tap referenced file row -> inline drawer shows Copy Path and Preview File actions
    fireEvent.click(screen.getByRole('button', { name: /index\.test\.ts.*L60/i }));
    expect(screen.getByRole('button', { name: /Chép đường dẫn/i })).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /Xem tệp/i })).toBeInTheDocument();

    // 3+ column GFM table offers Expand modal button
    fireEvent.click(screen.getByRole('button', { name: /Mở rộng/i }));
    expect(screen.getByText(/Bảng chi tiết \(3 cột · 1 dòng\)/i)).toBeInTheDocument();
  });

  it('supports Artifacts validity filters + Style 3B reader and Settings grouped sub-screens', async () => {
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
        serverBootId: 'boot_as',
        mode: 'tailscale',
        scheme: 'http',
      }),
    );

    vi.stubGlobal(
      'fetch',
      vi.fn().mockImplementation(async (url: string, init?: RequestInit) => {
        if (url.includes('/api/v1/command') && init?.body) {
          return {
            ok: true,
            status: 200,
            headers: new Headers({ 'content-type': 'application/json' }),
            json: async () => ({
              ok: true,
              server_boot_id: 'boot_as',
              seq_id: 2,
              artifact_content_md: 'VERDICT: PASS — Đã xác minh đầy đủ.\n\nXem [app.ts](file:///C:/repo/src/app.ts#L12).',
            }),
          };
        }
        return {
          ok: true,
          status: 200,
          headers: new Headers({ 'content-type': 'application/json' }),
          json: async () => ({
            ok: true,
            server_boot_id: 'boot_as',
            seq_id: 2,
            up_to_date: false,
            events: [],
            state: {
              server_boot_id: 'boot_as',
              seq_id: 2,
              domain_revisions: { artifacts: 1 },
              artifacts: [
                {
                  artifact_id: 'art-1',
                  project_id: 'p1',
                  task_id: 'TASK-101',
                  operation_id: 'OP-1',
                  category: 'verification',
                  artifact_type: 'verification_report',
                  title: 'Báo cáo kiểm chứng Carbon',
                  producer_slot: 'carbon',
                  validity_status: 'valid',
                  location_ref: '.bridge/verify.md',
                  summary_md: 'Đạt kiểm chứng.',
                  updated_at: '24/12 10:00',
                },
              ],
              budgets: [
                { key: 'fix', label: 'Sửa lỗi Neon', used: 1, limit: 5, default_limit: 5, can_reset_used: true },
              ],
              slots: [],
            },
          }),
        };
      }),
    );

    render(<App />);

    // Open Artifacts tab, filter valid, open full-screen reader (hides bottom nav)
    fireEvent.click(screen.getByRole('button', { name: /Thành phẩm/i }));
    await waitFor(() => {
      expect(screen.getByText(/Báo cáo kiểm chứng Carbon/i)).toBeInTheDocument();
    });
    expect(screen.getByRole('button', { name: /^Hợp lệ$/i })).toBeInTheDocument();
    fireEvent.click(screen.getByText(/Báo cáo kiểm chứng Carbon/i));
    await waitFor(() => {
      expect(screen.getByText(/Bằng chứng kiểm chứng độc lập \(Carbon\)/i)).toBeInTheDocument();
    });
    expect(screen.queryByRole('navigation')).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: /Quay lại/i }));
    expect(screen.getByRole('navigation')).toBeInTheDocument();

    // Open Settings tab, drill into Budgets sub-screen (hides bottom nav), then return
    fireEvent.click(screen.getByRole('button', { name: /Cài đặt/i }));
    expect(screen.getByText(/7\. Thực thi & Ngân sách/i)).toBeInTheDocument();
    fireEvent.click(screen.getByText(/7\. Thực thi & Ngân sách/i));
    expect(screen.getByText(/Sửa lỗi Neon/i)).toBeInTheDocument();
    expect(screen.queryByRole('navigation')).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: /^Cài đặt$/i }));
    expect(screen.getByRole('navigation')).toBeInTheDocument();
  });

  it('switches coordinator agent Codex <-> Carbon in Settings/Interaction and shows quota rescue banner', async () => {
    localStorage.setItem(
      'bridge_pwa_endpoint_v1',
      JSON.stringify({
        mode: 'tailscale',
        scheme: 'http',
        host: '127.0.0.1',
        port: 47821,
        token: 'tok-test',
        deviceId: 'dev-test',
        pcName: 'PC-Test',
        ntfyServer: 'https://ntfy.sh',
        ntfyTopic: 'topic-test',
        serverBootId: 'boot_coord',
      }),
    );

    const dispatched: Array<{ action: string; payload: Record<string, unknown> }> = [];
    let coord = 'codex';
    let seq = 1;
    vi.stubGlobal(
      'fetch',
      vi.fn(async (url: string, init?: RequestInit) => {
        if (String(url).includes('/api/v1/command')) {
          const body = JSON.parse(String(init?.body || '{}'));
          dispatched.push({ action: body.action, payload: body.payload });
          if (body.action === 'update_app_setting' && body.payload?.key === 'coordinator_agent') {
            coord = String(body.payload.value);
            seq += 1;
          }
          return {
            ok: true,
            status: 200,
            headers: new Headers({ 'content-type': 'application/json' }),
            json: async () => ({
              ok: true,
              message: 'ok',
              server_boot_id: 'boot_coord',
              seq_id: seq,
              data: {},
            }),
          };
        }
        return {
          ok: true,
          status: 200,
          headers: new Headers({ 'content-type': 'application/json' }),
          json: async () => ({
            ok: true,
            server_boot_id: 'boot_coord',
            seq_id: seq,
            up_to_date: false,
            events: [],
            state: {
              server_boot_id: 'boot_coord',
              seq_id: seq,
              domain_revisions: { chat: seq, workflow: 1 },
              settings: {
                coordinator_agent: coord,
                codex_quota_exhausted: true,
              },
              group_messages: [
                {
                  id: 1,
                  message_uid: 'u1',
                  translation_key: 'msg:codex:u1',
                  slot_id: 'codex',
                  sender_kind: 'you',
                  author: 'Bạn',
                  model_badge: '',
                  meta: '',
                  body: 'Lập kế hoạch sửa bug xuất WAV',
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
                  message_uid: 'e1',
                  translation_key: 'msg:codex:e1',
                  slot_id: 'codex',
                  sender_kind: 'error',
                  author: 'Codex',
                  model_badge: '',
                  meta: '',
                  body: 'You have hit your usage limit (429)',
                  translated_vi: '',
                  is_translating: false,
                  translation_error: '',
                  status: 'failed',
                  status_text: '',
                  streaming: false,
                  created_at_ms: 2000,
                },
              ],
              slots: [],
            },
          }),
        };
      }),
    );

    render(<App />);

    // Open Kênh Chung and verify rescue banner shows when Codex quota is exhausted
    await waitFor(() => {
      expect(screen.getByText(/Kênh Chung — Codex/i)).toBeInTheDocument();
    });
    fireEvent.click(screen.getByText(/Kênh Chung — Codex/i));
    await waitFor(() => {
      expect(screen.getByText(/Codex đã hết hạn mức/i)).toBeInTheDocument();
      expect(screen.getByRole('button', { name: /Chuyển sang Carbon & Gửi lại câu vừa rồi/i })).toBeInTheDocument();
    });

    // Click quick rescue button -> updates coordinator_agent to carbon & resends last user message
    await act(async () => {
      fireEvent.click(screen.getByRole('button', { name: /Chuyển sang Carbon & Gửi lại câu vừa rồi/i }));
    });
    await waitFor(() => {
      expect(
        dispatched.some(
          (d) =>
            d.action === 'update_app_setting' &&
            d.payload.key === 'coordinator_agent' &&
            d.payload.value === 'carbon',
        ),
      ).toBe(true);
      expect(
        dispatched.some(
          (d) =>
            d.action === 'send_message' &&
            d.payload.text === 'Lập kế hoạch sửa bug xuất WAV',
        ),
      ).toBe(true);
    });

    // Navigate to Settings and verify Đặc vụ Điều phối chính card exists
    fireEvent.click(screen.getByRole('button', { name: /Quay lại/i }));
    fireEvent.click(screen.getByRole('button', { name: /Cài đặt/i }));
    expect(screen.getByText(/Đặc vụ Điều phối chính/i)).toBeInTheDocument();
    expect(screen.getAllByText(/04 · Carbon/i).length).toBeGreaterThanOrEqual(2);
  });

  it('guards mobile horizontal overflow and supports uploading up to 10 chat images', async () => {
    localStorage.setItem(
      'bridge_pwa_endpoint_v1',
      JSON.stringify({
        mode: 'tailscale',
        scheme: 'http',
        host: '127.0.0.1',
        port: 47821,
        token: 'tok-test',
        deviceId: 'dev-test',
        pcName: 'PC-Test',
        ntfyServer: 'https://ntfy.sh',
        ntfyTopic: 'topic-test',
        serverBootId: 'boot_img',
      }),
    );

    if (typeof URL.createObjectURL !== 'function') {
      Object.defineProperty(URL, 'createObjectURL', {
        writable: true,
        value: vi.fn(() => 'blob:mock-preview'),
      });
    }
    if (typeof URL.revokeObjectURL !== 'function') {
      Object.defineProperty(URL, 'revokeObjectURL', {
        writable: true,
        value: vi.fn(),
      });
    }

    let uploadCount = 0;
    const dispatched: Array<{ action: string; payload: Record<string, unknown> }> = [];
    vi.stubGlobal(
      'fetch',
      vi.fn(async (url: string, init?: RequestInit) => {
        const u = String(url);
        if (u.includes('/api/v1/chat-image') && (init?.method ?? 'GET').toUpperCase() === 'POST') {
          uploadCount += 1;
          const id = `img_20261224_180000_${String(uploadCount).padStart(8, '0')}.png`;
          return {
            ok: true,
            status: 200,
            headers: new Headers({ 'content-type': 'application/json' }),
            json: async () => ({
              ok: true,
              image_id: id,
              file_name: `shot_${uploadCount}.png`,
              mime_type: 'image/png',
              download_url: `/api/v1/chat-image?id=${id}`,
            }),
          };
        }
        if (u.includes('/api/v1/chat-image')) {
          return {
            ok: true,
            status: 200,
            headers: new Headers({ 'content-type': 'image/png' }),
            blob: async () => new Blob([new Uint8Array([0x89, 0x50, 0x4e, 0x47])], { type: 'image/png' }),
          };
        }
        if (u.includes('/api/v1/command')) {
          const body = JSON.parse(String(init?.body || '{}'));
          dispatched.push({ action: body.action, payload: body.payload });
          return {
            ok: true,
            status: 200,
            headers: new Headers({ 'content-type': 'application/json' }),
            json: async () => ({
              ok: true,
              message: 'ok',
              server_boot_id: 'boot_img',
              seq_id: 2,
              data: {},
            }),
          };
        }
        return {
          ok: true,
          status: 200,
          headers: new Headers({ 'content-type': 'application/json' }),
          json: async () => ({
            ok: true,
            server_boot_id: 'boot_img',
            seq_id: 2,
            up_to_date: false,
            events: [],
            state: {
              server_boot_id: 'boot_img',
              seq_id: 2,
              domain_revisions: { chat: 2, workflow: 1 },
              settings: { coordinator_agent: 'codex' },
              group_messages: [
                {
                  id: 1,
                  message_uid: 'u-with-img',
                  translation_key: 'msg:codex:u-with-img',
                  slot_id: 'codex',
                  sender_kind: 'you',
                  author: 'Bạn',
                  model_badge: '',
                  meta: 'IMAGES=img_20261224_180000_aaaaaaaa.png',
                  body: 'Xem giúp tôi ảnh lỗi này',
                  translated_vi: '',
                  is_translating: false,
                  translation_error: '',
                  status: 'completed',
                  status_text: '',
                  streaming: false,
                  created_at_ms: 1000,
                  images: [
                    {
                      image_id: 'img_20261224_180000_aaaaaaaa.png',
                      file_name: 'error.png',
                      mime_type: 'image/png',
                      download_url: '/api/v1/chat-image?id=img_20261224_180000_aaaaaaaa.png',
                    },
                  ],
                },
                {
                  id: 2,
                  message_uid: 'a-long-token',
                  translation_key: 'msg:codex:a-long-token',
                  slot_id: 'codex',
                  sender_kind: 'agent',
                  author: 'Codex',
                  model_badge: 'gpt-5',
                  meta: '',
                  body: 'Đã nhận được ảnh và kiểm tra xong.',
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
        };
      }),
    );

    render(<App />);
    await waitFor(() => {
      expect(screen.getByText(/Kênh Chung — Codex/i)).toBeInTheDocument();
    });
    fireEvent.click(screen.getByText(/Kênh Chung — Codex/i));

    // Layout overflow & iOS flex-height invariants
    await waitFor(() => {
      expect(screen.getByTestId('agent-message-card')).toBeInTheDocument();
    });
    const agentCard = screen.getByTestId('agent-message-card');
    expect(agentCard.className).toContain('min-w-0');
    expect(agentCard.className).not.toContain('overflow-hidden');
    expect(agentCard.parentElement?.className).toContain('overflow-x-hidden');
    expect(screen.getByTestId('header-coord-switch')).toHaveTextContent(/ĐP: Codex/i);
    expect(screen.getByTestId('chat-message-images')).toBeInTheDocument();

    // Selecting 12 images caps staged uploads at 10 and displays warning toast
    const fileInput = screen.getByTestId('chat-image-input') as HTMLInputElement;
    const files = Array.from({ length: 12 }, (_, idx) =>
      new File([new Uint8Array([0x89, 0x50, 0x4e, 0x47])], `shot_${idx + 1}.png`, {
        type: 'image/png',
      }),
    );
    await act(async () => {
      fireEvent.change(fileInput, { target: { files } });
    });
    await waitFor(() => {
      expect(uploadCount).toBe(10);
      expect(screen.getByTestId('staged-image-strip')).toHaveTextContent('Đính kèm 10/10 ảnh');
    });
    expect(screen.getByTestId('app-top-toast')).toHaveTextContent(/Tối đa 10 ảnh/i);

    // Send image-only message (empty textarea allowed when images are ready)
    await waitFor(() => {
      expect(screen.getByRole('button', { name: /Gửi tin nhắn/i })).not.toBeDisabled();
    });
    await act(async () => {
      fireEvent.click(screen.getByRole('button', { name: /Gửi tin nhắn/i }));
    });
    await waitFor(() => {
      const sent = dispatched.find((d) => d.action === 'send_message');
      expect(sent).toBeTruthy();
      expect(Array.isArray(sent?.payload.image_ids)).toBe(true);
      expect((sent?.payload.image_ids as string[]).length).toBe(10);
    });
  });
});
