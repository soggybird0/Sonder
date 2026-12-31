// @ts-check
import { defineConfig } from 'astro/config';
import starlight from '@astrojs/starlight';

export default defineConfig({
	site: 'https://sonder.docs',
	integrations: [
		starlight({
			title: 'Sonder',
			description: 'Atomic transactions for Roblox - economy, ownership, and more.',
			components: {
				
			},
			favicon: '/favicon.svg',
			logo: {
				src: './src/assets/logo.svg',
				replacesTitle: false,
			},
			social: {
				github: 'https://github.com/soggybird0/Sonder',
			},
			editLink: {
				baseUrl: 'https://github.com/sonder-rb/sonder/edit/main/docs/',
			},
			customCss: ['./src/styles/custom.css'],
			sidebar: [
				{
					label: 'Start',
					items: [
						{ label: 'Introduction', slug: 'index' },
						{ label: 'Installation', slug: 'guides/installation' },
						{ label: 'Quick start', slug: 'guides/quick-start' },
					],
				},
				{
					label: 'Modules',
					items: [
						{ label: 'Overview', slug: 'modules/overview' },
						{ label: 'Schema & Declare', slug: 'modules/schema' },
						{ label: 'Economy', slug: 'modules/economy' },
						{ label: 'Ownership', slug: 'modules/ownership' },
						{ label: 'Access', slug: 'modules/access' },
						{ label: 'Inventory', slug: 'modules/inventory' },
						{ label: 'Quests', slug: 'modules/quests' },
						{ label: 'Seasons', slug: 'modules/seasons' },
						{ label: 'Promos', slug: 'modules/promos' },
						{ label: 'Events', slug: 'modules/events' },
						{ label: 'Admin', slug: 'modules/admin' },
						{ label: 'Analytics', slug: 'modules/analytics' },
						{ label: 'Gifting', slug: 'modules/gifting' },
						{ label: 'Integrity', slug: 'modules/integrity' },
						{ label: 'Client', slug: 'modules/client' },
					],
				},
				{
					label: 'Reference',
					items: [
						{ label: 'Types', slug: 'reference/types' },
						{ label: 'Server options', slug: 'reference/server-options' },
						{ label: 'Errors', slug: 'reference/errors' },
						{ label: 'Config keys', slug: 'reference/config' },
					],
				},
			],
			expressiveCode: {
  				themes: ['vesper', 'min-light'],
			},
			head: [
				{
					tag: 'script',
				},
			],
		}),
	],
});
