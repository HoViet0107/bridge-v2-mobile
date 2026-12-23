/** @type {import('tailwindcss').Config} */
export default {
  content: ['./index.html', './src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        bridge: {
          shell: '#F8FAFC',
          canvas: '#F7F8FA',
          surface: '#FFFFFF',
          subtle: '#F1F5F9',
          border: '#E2E8F0',
          borderStrong: '#CBD5E1',
          ink: '#0F172A',
          secondary: '#475569',
          muted: '#64748B',
          blue: '#2563EB',
          blueSoft: '#EFF6FF',
          blueBorder: '#BFDBFE',
          emerald: '#16A34A',
          emeraldSoft: '#F0FDF4',
          emeraldBorder: '#BBF7D0',
          amber: '#D97706',
          amberSoft: '#FEF3C7',
          amberBorder: '#FDE68A',
          red: '#DC2626',
          redSoft: '#FEF2F2',
          redBorder: '#FECACA',
          purple: '#7C3AED',
          purpleSoft: '#F5F3FF',
          teal: '#0F766E',
          tealSoft: '#CCFBF1',
          tealBorder: '#99F6E4',
        },
      },
      fontFamily: {
        sans: ['-apple-system', 'BlinkMacSystemFont', '"SF Pro Text"', '"Segoe UI"', 'Roboto', 'Helvetica', 'Arial', 'sans-serif'],
        mono: ['ui-monospace', 'SFMono-Regular', 'Menlo', 'Monaco', 'Consolas', 'monospace'],
      },
    },
  },
  plugins: [],
};
