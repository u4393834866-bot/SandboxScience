<template>
    <main class="temperature-page">
        <header class="page-header">
            <NuxtLink to="/" class="back-link">← Sandbox Science</NuxtLink>
            <div>
                <p class="eyebrow">EXPERIMENTAL PHYSICS SANDBOX</p>
                <h1>Multidimensional Temperature Universe</h1>
                <p class="subtitle">Исследовательская симуляция пространства и температурных координат</p>
            </div>
        </header>
        <iframe
            class="simulation-frame"
            src="/multidimensional-temperature-universe/index.html"
            title="Multidimensional Temperature Universe simulation"
            allow="fullscreen"
        />
    </main>
</template>

<script setup lang="ts">
definePageMeta({ layout: 'life' })
useHead({ title: 'Multidimensional Temperature Universe' })
</script>

<style scoped>
.temperature-page {
    min-height: 100vh;
    display: flex;
    flex-direction: column;
    background: #080d18;
    color: #edf4ff;
}
.page-header {
    display: flex;
    align-items: center;
    gap: 24px;
    padding: 18px 24px;
    border-bottom: 1px solid #263752;
    background: #0c1524;
}
.back-link {
    color: #78d9ee;
    white-space: nowrap;
    text-decoration: none;
    font-size: 13px;
}
.eyebrow {
    margin: 0 0 3px;
    color: #61d8f2;
    font-size: 10px;
    letter-spacing: .16em;
    font-weight: 800;
}
h1 { margin: 0; font-size: clamp(18px, 2.4vw, 26px); font-weight: 750; }
.subtitle { margin: 3px 0 0; color: #9aacc2; font-size: 12px; }
.simulation-frame {
    display: block;
    width: 100%;
    flex: 1;
    min-height: calc(100vh - 100px);
    border: 0;
    background: #080d18;
}
@media (max-width: 640px) {
    .page-header { align-items: flex-start; flex-direction: column; gap: 10px; padding: 14px; }
    .simulation-frame { min-height: calc(100vh - 125px); }
}
</style>
