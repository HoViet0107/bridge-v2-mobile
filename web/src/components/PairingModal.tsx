import React, { useEffect, useRef, useState } from 'react';
import jsQR from 'jsqr';
import { Camera, CheckCircle2, ClipboardPaste, ImageUp, Keyboard, QrCode, ShieldCheck } from 'lucide-react';
import { parsePairingInput } from '../core/btun1';
import { useBridgeStore } from '../core/syncStore';
import { BottomSheet, BridgeCard, BusyButton } from './UiAtoms';

export const PairingModal: React.FC = () => {
  const store = useBridgeStore();
  const [mode, setMode] = useState<'qr' | 'paste' | 'manual'>('qr');
  const [pasteText, setPasteText] = useState('');
  const [host, setHost] = useState('');
  const [port, setPort] = useState('47821');
  const [pin, setPin] = useState('');
  const [nonce, setNonce] = useState('');
  const [tunnelKey, setTunnelKey] = useState('');
  const [camActive, setCamActive] = useState(false);
  const [scanMsg, setScanMsg] = useState('');

  const videoRef = useRef<HTMLVideoElement | null>(null);
  const streamRef = useRef<MediaStream | null>(null);
  const rafRef = useRef<number | null>(null);
  const fileInputRef = useRef<HTMLInputElement | null>(null);

  const stopCamera = () => {
    if (rafRef.current) {
      cancelAnimationFrame(rafRef.current);
      rafRef.current = null;
    }
    if (streamRef.current) {
      streamRef.current.getTracks().forEach((t) => t.stop());
      streamRef.current = null;
    }
    setCamActive(false);
  };

  useEffect(() => {
    if (!store.showPairingSheet) stopCamera();
    return () => stopCamera();
  }, [store.showPairingSheet]);

  const handleDecodedQR = async (raw: string) => {
    const parsed = parsePairingInput(raw);
    if (!parsed) {
      setScanMsg('Mã QR không đúng định dạng Bridge V2.');
      return;
    }
    stopCamera();
    setScanMsg(`Đã nhận diện PC: ${parsed.pcName} — đang ghép đôi...`);
    await store.pairWithPC(parsed);
  };

  const startCameraScan = async () => {
    setScanMsg('');
    if (!navigator.mediaDevices?.getUserMedia) {
      setScanMsg('Trình duyệt chưa cấp camera. Hãy dùng nút "Chụp / Chọn ảnh mã QR".');
      return;
    }
    try {
      const stream = await navigator.mediaDevices.getUserMedia({
        video: { facingMode: { ideal: 'environment' } },
        audio: false,
      });
      streamRef.current = stream;
      setCamActive(true);
      const canvas = document.createElement('canvas');
      const ctx = canvas.getContext('2d', { willReadFrequently: true });

      const tick = () => {
        const video = videoRef.current;
        if (!streamRef.current) return;
        if (video && video.readyState >= 2 && ctx) {
          canvas.width = video.videoWidth;
          canvas.height = video.videoHeight;
          ctx.drawImage(video, 0, 0, canvas.width, canvas.height);
          const imgData = ctx.getImageData(0, 0, canvas.width, canvas.height);
          const code = jsQR(imgData.data, imgData.width, imgData.height, { inversionAttempts: 'attemptBoth' });
          if (code && code.data) {
            void handleDecodedQR(code.data);
            return;
          }
        }
        rafRef.current = requestAnimationFrame(tick);
      };
      window.setTimeout(() => {
        if (videoRef.current && streamRef.current) {
          videoRef.current.srcObject = streamRef.current;
          void videoRef.current.play().catch(() => {});
        }
        rafRef.current = requestAnimationFrame(tick);
      }, 60);
    } catch {
      setScanMsg('Không mở được camera. Bấm "Chụp / Chọn ảnh mã QR" hoặc dán link ghép đôi.');
    }
  };

  const handleImageFile = async (e: React.ChangeEvent<HTMLInputElement>) => {
    const file = e.target.files?.[0];
    e.target.value = '';
    if (!file) return;
    setScanMsg('Đang đọc mã QR từ ảnh...');
    try {
      const url = URL.createObjectURL(file);
      const img = new Image();
      img.onload = () => {
        const maxDim = 1280;
        const scale = Math.min(1, maxDim / Math.max(img.width, img.height));
        const w = Math.max(1, Math.round(img.width * scale));
        const h = Math.max(1, Math.round(img.height * scale));
        const canvas = document.createElement('canvas');
        canvas.width = w;
        canvas.height = h;
        const ctx = canvas.getContext('2d');
        if (ctx) {
          ctx.drawImage(img, 0, 0, w, h);
          const imgData = ctx.getImageData(0, 0, w, h);
          const code = jsQR(imgData.data, w, h, { inversionAttempts: 'attemptBoth' });
          if (code && code.data) {
            void handleDecodedQR(code.data);
          } else {
            setScanMsg('Không tìm thấy mã QR rõ nét trong ảnh. Hãy chụp gần hơn và đủ sáng.');
          }
        }
        URL.revokeObjectURL(url);
      };
      img.onerror = () => {
        setScanMsg('Không đọc được tệp ảnh này.');
        URL.revokeObjectURL(url);
      };
      img.src = url;
    } catch {
      setScanMsg('Lỗi xử lý ảnh QR.');
    }
  };

  const submitPaste = async () => {
    const parsed = parsePairingInput(pasteText);
    if (!parsed) {
      setScanMsg('Nội dung dán chưa đúng định dạng bridgemobile://pair?... hoặc JSON.');
      return;
    }
    await store.pairWithPC(parsed);
  };

  const submitManual = async (e: React.FormEvent) => {
    e.preventDefault();
    const isCf = host.toLowerCase().includes('trycloudflare.com') || host.toLowerCase().startsWith('https://');
    await store.pairWithPC({
      host,
      port: parseInt(port, 10) || (isCf ? 443 : 47821),
      pin,
      nonce,
      scheme: isCf ? 'https' : 'http',
      mode: isCf ? 'cloudflare' : 'tailscale',
      tunnelKey,
    });
  };

  return (
    <BottomSheet
      open={store.showPairingSheet}
      title="Ghép đôi với Bridge V2 PC"
      subtitle="Chỉ cần ghép đôi 1 lần — tự dò lại link Cloudflare Tunnel khi PC khởi động lại"
      onClose={() => {
        stopCamera();
        store.setShowPairingSheet(false);
      }}
    >
      <div className="grid grid-cols-3 gap-1.5 bg-[#E2E8F0]/70 p-1 rounded-xl">
        {[
          { id: 'qr', label: 'Quét QR', icon: <QrCode className="w-3.5 h-3.5" /> },
          { id: 'paste', label: 'Dán mã', icon: <ClipboardPaste className="w-3.5 h-3.5" /> },
          { id: 'manual', label: 'Thủ công', icon: <Keyboard className="w-3.5 h-3.5" /> },
        ].map((item) => (
          <button
            key={item.id}
            type="button"
            onClick={() => {
              stopCamera();
              setScanMsg('');
              setMode(item.id as 'qr' | 'paste' | 'manual');
            }}
            className={`inline-flex items-center justify-center gap-1 py-2 rounded-lg text-[12px] font-bold ${
              mode === item.id ? 'bg-white text-[#2563EB] shadow-sm' : 'text-[#475569]'
            }`}
          >
            {item.icon}
            {item.label}
          </button>
        ))}
      </div>

      {mode === 'qr' && (
        <BridgeCard>
          <div className="text-[12.5px] text-[#475569]">
            Mở <b>Bridge V2 PC → Cài đặt → 2. Kết nối</b> để hiển thị mã QR ghép đôi.
          </div>

          {camActive ? (
            <div className="relative rounded-xl overflow-hidden bg-black aspect-square max-h-[280px] mx-auto w-full">
              <video ref={videoRef} playsInline muted className="w-full h-full object-cover" />
              <div className="absolute inset-8 border-2 border-[#60A5FA] rounded-xl pointer-events-none" />
            </div>
          ) : (
            <div className="rounded-xl bg-[#F1F5F9] border border-dashed border-[#CBD5E1] py-7 flex flex-col items-center gap-2 text-[#475569]">
              <Camera className="w-8 h-8 text-[#2563EB]" />
              <div className="text-[12.5px] font-semibold">Quét camera trực tiếp hoặc chọn ảnh chụp QR</div>
            </div>
          )}

          <div className="grid grid-cols-1 gap-2">
            <input
              ref={fileInputRef}
              type="file"
              accept="image/*"
              capture="environment"
              className="hidden"
              onChange={handleImageFile}
            />
            <BusyButton
              title="Chụp / Chọn ảnh mã QR (Khuyên dùng iOS)"
              icon={<ImageUp className="w-4 h-4" />}
              variant="primary"
              isBusy={store.isActionBusy('pair_pc')}
              fullWidth
              onClick={() => fileInputRef.current?.click()}
            />
            {!camActive ? (
              <BusyButton
                title="Mở camera quét trực tiếp"
                icon={<Camera className="w-4 h-4" />}
                variant="outline"
                fullWidth
                onClick={() => void startCameraScan()}
              />
            ) : (
              <BusyButton title="Tắt camera" variant="outline" fullWidth onClick={stopCamera} />
            )}
          </div>
        </BridgeCard>
      )}

      {mode === 'paste' && (
        <BridgeCard>
          <div className="text-[12.5px] text-[#475569]">
            Dán nguyên chuỗi <code>bridgemobile://pair?...</code> hoặc JSON ghép đôi từ PC.
          </div>
          <textarea
            value={pasteText}
            onChange={(e) => setPasteText(e.target.value)}
            rows={4}
            placeholder="bridgemobile://pair?m=cf&host=xxx.trycloudflare.com&port=443&pin=123456&tk=..."
            className="w-full rounded-xl border border-[#CBD5E1] bg-white p-3 text-[12.5px] font-mono focus:outline-none focus:border-[#2563EB]"
          />
          <BusyButton
            title="Ghép đôi ngay"
            icon={<CheckCircle2 className="w-4 h-4" />}
            variant="primary"
            isBusy={store.isActionBusy('pair_pc')}
            disabled={!pasteText.trim()}
            fullWidth
            onClick={() => void submitPaste()}
          />
        </BridgeCard>
      )}

      {mode === 'manual' && (
        <form onSubmit={submitManual}>
          <BridgeCard>
            <label className="flex flex-col gap-1">
              <span className="text-[12px] font-semibold text-[#475569]">Địa chỉ PC (Cloudflare HTTPS hoặc IP Tailscale)</span>
              <input
                value={host}
                onChange={(e) => setHost(e.target.value)}
                placeholder="https://xxxx.trycloudflare.com"
                className="rounded-xl border border-[#CBD5E1] px-3 py-2.5 text-[13px] font-mono focus:outline-none focus:border-[#2563EB]"
                required
              />
            </label>
            <div className="grid grid-cols-2 gap-2">
              <label className="flex flex-col gap-1">
                <span className="text-[12px] font-semibold text-[#475569]">Cổng (CF: 443)</span>
                <input
                  value={port}
                  onChange={(e) => setPort(e.target.value)}
                  inputMode="numeric"
                  className="rounded-xl border border-[#CBD5E1] px-3 py-2.5 text-[13px] font-mono focus:outline-none focus:border-[#2563EB]"
                />
              </label>
              <label className="flex flex-col gap-1">
                <span className="text-[12px] font-semibold text-[#475569]">Mã PIN (6 số)</span>
                <input
                  value={pin}
                  onChange={(e) => setPin(e.target.value)}
                  inputMode="numeric"
                  placeholder="123456"
                  className="rounded-xl border border-[#CBD5E1] px-3 py-2.5 text-[13px] font-mono focus:outline-none focus:border-[#2563EB]"
                  required
                />
              </label>
            </div>
            <label className="flex flex-col gap-1">
              <span className="text-[12px] font-semibold text-[#475569]">Khóa Tunnel (nếu dùng Cloudflare)</span>
              <input
                value={tunnelKey}
                onChange={(e) => setTunnelKey(e.target.value)}
                placeholder="tk_..."
                className="rounded-xl border border-[#CBD5E1] px-3 py-2.5 text-[13px] font-mono focus:outline-none focus:border-[#2563EB]"
              />
            </label>
            <label className="flex flex-col gap-1">
              <span className="text-[12px] font-semibold text-[#475569]">Nonce (tùy chọn)</span>
              <input
                value={nonce}
                onChange={(e) => setNonce(e.target.value)}
                className="rounded-xl border border-[#CBD5E1] px-3 py-2.5 text-[13px] font-mono focus:outline-none focus:border-[#2563EB]"
              />
            </label>
            <BusyButton
              type="submit"
              title="Xác thực & Ghép đôi"
              icon={<ShieldCheck className="w-4 h-4" />}
              variant="primary"
              isBusy={store.isActionBusy('pair_pc')}
              fullWidth
            />
          </BridgeCard>
        </form>
      )}

      {scanMsg && (
        <div className="px-3 py-2.5 rounded-xl bg-[#FEF3C7] border border-[#FDE68A] text-[12.5px] font-medium text-[#92400E]">
          {scanMsg}
        </div>
      )}

      <div className="px-3 py-2.5 rounded-xl bg-[#EFF6FF] border border-[#BFDBFE] text-[11.5px] text-[#1E3A8A] leading-snug">
        🔒 Token ghép đôi chỉ lưu cục bộ trên iPhone của bạn (<code>localStorage</code> dưới origin cố định). Mã nguồn web trên GitHub không chứa bất kỳ khóa hay mật khẩu nào.
      </div>
    </BottomSheet>
  );
};
