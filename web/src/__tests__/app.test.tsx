import { render, screen, fireEvent } from '@testing-library/react';
import { describe, expect, it, beforeEach } from 'vitest';
import App from '../App';

describe('Bridge V2 Mobile Web PWA 5-tab UI', () => {
  beforeEach(() => {
    localStorage.clear();
    window.history.replaceState({}, '', '/');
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
});
