"""
Análise de tempo de geração.

Plota tempo (ms) vs número de salas e área do mapa para verificar:
- Complexidade empírica do algoritmo
- Viabilidade prática do gerador (tempos abaixo de 100ms para mapas usuais)
- Existência de outliers
"""
from __future__ import annotations
import os

import matplotlib.pyplot as plt
import numpy as np

from metrics import DungeonMetrics


def plot_generation_time(samples: list[DungeonMetrics], output_path: str) -> None:
    """Figura 1×2: tempo vs número de salas e tempo vs área do mapa."""
    fig, axes = plt.subplots(1, 2, figsize=(14, 5.5), dpi=120)

    times = np.array([s.generation_time_ms for s in samples])
    rooms = np.array([s.room_count for s in samples])
    areas = np.array([s.map_width * s.map_height for s in samples])

    # Plot 1: tempo × número de salas
    ax = axes[0]
    ax.scatter(rooms, times, alpha=0.55, color="tab:purple",
               s=28, edgecolors="white", linewidths=0.4)
    has_legend_1 = False
    if len(rooms) > 1 and np.var(rooms) > 0:
        a, b = np.polyfit(rooms, times, 1)
        x_line = np.array([rooms.min(), rooms.max()])
        ax.plot(x_line, a * x_line + b, color="crimson", linestyle="--",
                linewidth=1.8, alpha=0.85,
                label=f"y = {a:.2f}·x + {b:.1f}")
        has_legend_1 = True
    ax.set_xlabel("Número de salas", fontsize=11)
    ax.set_ylabel("Tempo de geração (ms)", fontsize=11)
    ax.set_title("Tempo × Número de salas", fontsize=12, fontweight="bold")
    ax.grid(True, alpha=0.3)
    if has_legend_1:
        ax.legend(loc="best", fontsize=10)

    # Plot 2: tempo × área do mapa
    ax = axes[1]
    ax.scatter(areas, times, alpha=0.55, color="tab:cyan",
               s=28, edgecolors="white", linewidths=0.4)
    has_legend_2 = False
    if len(areas) > 1 and np.var(areas) > 0:
        a, b = np.polyfit(areas, times, 1)
        x_line = np.array([areas.min(), areas.max()])
        ax.plot(x_line, a * x_line + b, color="crimson", linestyle="--",
                linewidth=1.8, alpha=0.85,
                label=f"y = {a:.4f}·x + {b:.1f}")
        has_legend_2 = True
    ax.set_xlabel("Área do mapa (células)", fontsize=11)
    ax.set_ylabel("Tempo de geração (ms)", fontsize=11)
    ax.set_title("Tempo × Área do mapa", fontsize=12, fontweight="bold")
    ax.grid(True, alpha=0.3)
    if has_legend_2:
        ax.legend(loc="best", fontsize=10)

    # Anotações com estatísticas globais (no rodapé, abaixo dos plots)
    stats_text = (
        f"n = {len(samples)}    "
        f"μ = {float(np.mean(times)):.1f} ms    "
        f"σ = {float(np.std(times)):.1f} ms    "
        f"min = {float(np.min(times)):.0f} ms    "
        f"max = {float(np.max(times)):.0f} ms"
    )
    fig.text(0.5, 0.005, stats_text, fontsize=10, ha="center",
             family="monospace",
             bbox=dict(boxstyle="round,pad=0.4",
                       facecolor="white", edgecolor="gray", alpha=0.9))

    fig.suptitle("Análise de tempo de geração",
                 fontsize=13, fontweight="bold", y=1.00)
    fig.tight_layout(rect=(0, 0.05, 1, 1))
    fig.savefig(output_path, bbox_inches="tight")
    plt.close(fig)
    print(f"  salvou {output_path}")
