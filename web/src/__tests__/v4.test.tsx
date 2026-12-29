import { render, screen, fireEvent } from '@testing-library/react';
import { describe, expect, it, beforeEach } from 'vitest';
import { App } from '../App';

describe('Bridge V2 V4.0 Web responsive & parity features', () => {
  beforeEach(() => {
    localStorage.clear();
  });

  it('renders responsive laptop left sidebar when viewport > 1024px', () => {
    const orig = window.innerWidth;
    Object.defineProperty(window, 'innerWidth', { writable: true, configurable: true, value: 1440 });
    render(<App />);
    expect(screen.getByText(/V4\.0 · GPT-6\.2 Sol/i)).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /Tương tác/i })).toBeInTheDocument();
    expect(screen.getByRole('button', { name: /Quy trình/i })).toBeInTheDocument();
    Object.defineProperty(window, 'innerWidth', { writable: true, configurable: true, value: orig });
  });

  it('shows mobile 5-tab bar on phone viewport (390px) and switches tabs smoothly', () => {
    const orig = window.innerWidth;
    Object.defineProperty(window, 'innerWidth', { writable: true, configurable: true, value: 390 });
    render(<App />);
    expect(screen.queryByText(/V4\.0 · GPT-6\.2 Sol/i)).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole('button', { name: /Đặc vụ/i }));
    expect(screen.getByText(/6 Slot chính/i)).toBeInTheDocument();
    Object.defineProperty(window, 'innerWidth', { writable: true, configurable: true, value: orig });
  });
});
