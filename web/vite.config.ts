import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
// GitHub Pages: https://taeahn1.github.io/small-board/app/
export default defineConfig({ plugins: [react()], base: './', build: { outDir: '../docs/app', emptyOutDir: true } })
