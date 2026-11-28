<template>
    <section class="space-y-3">
        <p class="text-xs text-slate-300">
            Effective magnetic fields and electric charge are calculated on the GPU. Values are independent for each particle type.
        </p>
        <div class="space-y-2">
            <div v-for="(strength, i) in store.magneticStrength" :key="'type-'+i" class="rounded-lg bg-slate-900/60 p-2 space-y-2">
                <div class="flex items-center gap-2">
                    <span class="text-xs font-semibold text-slate-200">Type {{ i + 1 }}</span>
                    <span class="text-[10px] text-slate-400">Field + charge</span>
                </div>
                <div class="grid grid-cols-2 gap-2">
                    <label class="text-[11px] text-slate-300">Field strength
                        <input type="number" step="any" v-model.number="store.magneticStrength[i]" @change="emitUpdate"
                               class="mt-1 w-full min-w-0 rounded border border-slate-600 bg-slate-950 px-2 py-1 text-xs text-white">
                    </label>
                    <label class="text-[11px] text-slate-300">Field radius
                        <input type="number" min="0" step="any" v-model.number="store.magneticRadius[i]" @change="emitUpdate"
                               class="mt-1 w-full min-w-0 rounded border border-slate-600 bg-slate-950 px-2 py-1 text-xs text-white">
                    </label>
                    <label class="text-[11px] text-slate-300">Field shape
                        <select v-model.number="store.magneticShape[i]" @change="emitUpdate"
                                class="mt-1 w-full rounded border border-slate-600 bg-slate-950 px-2 py-1 text-xs text-white">
                            <option :value="0">Radial</option>
                            <option :value="1">Dipole-like</option>
                            <option :value="2">Vortex</option>
                        </select>
                    </label>
                    <label class="text-[11px] text-slate-300">Electric charge
                        <input type="number" step="any" v-model.number="store.electricCharge[i]" @change="emitUpdate"
                               class="mt-1 w-full min-w-0 rounded border border-slate-600 bg-slate-950 px-2 py-1 text-xs text-white">
                    </label>
                </div>
            </div>
        </div>
        <div class="rounded-lg bg-slate-900/60 p-2 space-y-2">
            <div class="flex items-center justify-between gap-2">
                <p class="text-xs font-semibold text-slate-200">Magnetic interaction by type</p>
                <span class="text-[10px] text-slate-400">Source → target</span>
            </div>
            <p class="text-[10px] text-slate-400">Each cell scales the magnetic field of the row type acting on the column type. Zero disables this pair.</p>
            <div class="overflow-x-auto">
                <table class="w-full border-separate border-spacing-1 text-center">
                    <thead><tr>
                        <th class="text-[10px] text-slate-500">From / to</th>
                        <th v-for="(_, j) in store.magneticStrength" :key="'head-'+j" class="text-[10px] text-slate-300">{{ j + 1 }}</th>
                    </tr></thead>
                    <tbody>
                        <tr v-for="(row, i) in store.magneticInteractionMatrix" :key="'row-'+i">
                            <th class="text-[10px] text-slate-300">{{ i + 1 }}</th>
                            <td v-for="(value, j) in row" :key="i+'-'+j">
                                <input type="number" step="any" v-model.number="store.magneticInteractionMatrix[i][j]" @change="emitUpdate"
                                       class="w-14 rounded border border-slate-600 bg-slate-950 px-1 py-1 text-center text-[10px] text-white">
                            </td>
                        </tr>
                    </tbody>
                </table>
            </div>
        </div>
        <p class="text-[10px] leading-relaxed text-amber-200/80">
            This is an experimental 2D field model, not full Maxwell electrodynamics: dipole orientation is fixed horizontally and the vortex shape adds tangential force.
        </p>
    </section>
</template>

<script lang="ts">
import { defineComponent } from "vue";
export default defineComponent({
    props: { store: { type: Object, required: true } },
    emits: ["update"],
    setup(props, { emit }) {
        const emitUpdate = () => emit("update");
        return { store: props.store, emitUpdate };
    }
});
</script>
