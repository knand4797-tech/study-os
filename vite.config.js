import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import { VitePWA } from 'vite-plugin-pwa'
export default defineConfig({
 plugins: [
  react(),
  VitePWA({
   registerType: 'autoUpdate',
   manifest: {
    name: 'AIAPGET 2027 Study OS',
    short_name: 'Study OS',
    start_url: '.',
    scope: '.',
    display: 'standalone',
    background_color: '#F8F5EE',
    theme_color: '#0F766E',
    icons: [
     { src: 'pwa-192.png', sizes: '192x192', type: 'image/png' },
     { src: 'pwa-512.png', sizes: '512x512', type: 'image/png', purpose: 'any maskable' }
    ]
   },
   workbox: { navigateFallback: 'index.html' }
  })
 ]
})
