import React, { useState } from 'react';
import { Check, Folder, Plus } from 'lucide-react';
import { useBridgeStore } from '../core/syncStore';
import { BottomSheet, BridgeCard, BusyButton } from './UiAtoms';

export const ProjectSelectorSheet: React.FC = () => {
  const store = useBridgeStore();
  const [adding, setAdding] = useState(false);
  const [name, setName] = useState('');
  const [wsPath, setWsPath] = useState('');

  return (
    <BottomSheet
      open={store.showProjectSheet}
      title="Chọn dự án trên PC"
      subtitle={store.state.active_workspace_path || 'Đồng bộ trực tiếp với Bridge V2 PC'}
      onClose={() => {
        setAdding(false);
        store.setShowProjectSheet(false);
      }}
    >
      {store.state.projects.length === 0 ? (
        <div className="text-[13px] text-[#64748B] text-center py-6">
          Chưa có dự án nào được đồng bộ từ PC.
        </div>
      ) : (
        <div className="flex flex-col gap-2">
          {store.state.projects.map((p) => (
            <button
              key={p.project_id}
              type="button"
              onClick={() => {
                void store.dispatchCommand(
                  `sel_proj_${p.project_id}`,
                  'select_project',
                  { project_id: p.project_id },
                  {
                    onResponse: () => store.setShowProjectSheet(false),
                  },
                );
              }}
              className={`w-full text-left p-3 rounded-[14px] border flex items-center gap-3 ${
                p.is_selected ? 'bg-[#EFF6FF] border-[#BFDBFE]' : 'bg-white border-[#E2E8F0]'
              }`}
            >
              <div
                className={`w-9 h-9 rounded-xl flex items-center justify-center shrink-0 ${
                  p.is_selected ? 'bg-[#2563EB] text-white' : 'bg-[#F1F5F9] text-[#475569]'
                }`}
              >
                <Folder className="w-4 h-4" />
              </div>
              <div className="min-w-0 flex-1">
                <div className="text-[14px] font-bold text-[#0F172A] truncate">{p.name}</div>
                <div className="text-[11px] font-mono text-[#64748B] truncate">{p.workspace_path}</div>
              </div>
              {p.is_selected && <Check className="w-5 h-5 text-[#2563EB] shrink-0" />}
            </button>
          ))}
        </div>
      )}

      {adding ? (
        <BridgeCard>
          <div className="text-[13.5px] font-bold text-[#0F172A]">Đăng ký dự án mới trên PC</div>
          <input
            value={name}
            onChange={(e) => setName(e.target.value)}
            placeholder="Tên dự án (ví dụ: VidiSub)"
            className="rounded-xl border border-[#CBD5E1] px-3 py-2.5 text-[13px] focus:outline-none focus:border-[#2563EB]"
          />
          <input
            value={wsPath}
            onChange={(e) => setWsPath(e.target.value)}
            placeholder="Đường dẫn thư mục Windows (ví dụ: C:\Users\...)"
            className="rounded-xl border border-[#CBD5E1] px-3 py-2.5 text-[12.5px] font-mono focus:outline-none focus:border-[#2563EB]"
          />
          <div className="grid grid-cols-2 gap-2">
            <BusyButton title="Hủy" variant="outline" onClick={() => setAdding(false)} />
            <BusyButton
              title="Thêm dự án"
              variant="primary"
              isBusy={store.isActionBusy('reg_proj')}
              disabled={!name.trim() || !wsPath.trim()}
              onClick={() => {
                void store.dispatchCommand(
                  'reg_proj',
                  'register_project',
                  { name: name.trim(), workspace_path: wsPath.trim() },
                  {
                    onResponse: () => {
                      setName('');
                      setWsPath('');
                      setAdding(false);
                      store.setShowProjectSheet(false);
                    },
                  },
                );
              }}
            />
          </div>
        </BridgeCard>
      ) : (
        <BusyButton
          title="Thêm dự án mới"
          icon={<Plus className="w-4 h-4" />}
          variant="outline"
          fullWidth
          onClick={() => setAdding(true)}
        />
      )}
    </BottomSheet>
  );
};
