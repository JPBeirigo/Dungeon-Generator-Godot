"""
Histogramas de distribuição para cada métrica.

Mostra a forma da distribuição de cada métrica individualmente — útil
para identificar bimodalidade, assimetria ou concentrações.
"""
from __future__ import annotations
import os

import matplotlib.pyplot as plt
import numpy as np

from metrics import DungeonMetrics


HIST_METRICS = [
    ("linearity",     "Linearidade",         "tab:blue"),
    ("leniency",      "Leniência",           "tab:cyan"),
    ("connectivity",  "Conectividade",       "tab:orange"),
    ("avg_depth",     "Profundidade média",  "tab:red"),
    ("density",       "Densidade",           "tab:green"),
    ("entropy",       "Entropia (bits)",     "tab:purple"),
]


def plot_histograms(samples: list[DungeonMetrics], output_path: str) -> None:
    """Gera uma figura 2×3 com histogramas das 6 métricas principais."""
    fig, axes = plt.subplots(2, 3, figsize=(15, 9), dpi=120)
    axes = axes.flatten()

    for idx, (attr, label, color) in enumerate(HIST_METRICS):
        ax = axes[idx]
        data = np.array([getattr(s, attr) for s in samples])

        # Histograma com 20 bins automaticamente ajustados aos dados
        n, bins, patches = ax.hist(data, bins=20, color=color, alpha=0.75,
                                   edgecolor="white", linewidth=0.6)

        # Linha vertical na média
        mean = float(np.mean(data))
        std = float(np.std(data))
        ax.axvline(mean, color="black", linestyle="--", linewidth=1.5,
                   label=f"μ = {mean:.3f}")

        # Faixa de ±1σ
        ax.axvspan(mean - std, mean + std, color="black", alpha=0.08,
                   label=f"σ = {std:.3f}")

        ax.set_xlabel(label, fontsize=11)
        ax.set_ylabel("Frequência", fontsize=10)
        ax.set_title(f"Distribuição de {label}", fontsize=11, fontweight="bold")
        ax.grid(True, alpha=0.3, axis="y")
        ax.legend(loc="best", fontsize=9)

    fig.suptitle(f"Histogramas das métricas — {len(samples)} dungeons",
                 fontsize=13, fontweight="bold", y=1.00)
    fig.tight_layout()
    fig.savefig(output_path, bbox_inches="tight")
    plt.close(fig)
    print(f"  salvou {output_path}")


def write_summary_stats(samples: list[DungeonMetrics], output_path: str) -> None:
    """Salva um arquivo de texto com estatísticas resumidas das métricas."""
    lines: list[str] = []
    lines.append(f"Resumo estatístico — {len(samples)} dungeons")
    lines.append("=" * 60)
    lines.append("")
    lines.append(f"{'Métrica':<24} {'média':>10} {'desv':>10} {'min':>10} {'max':>10}")
    lines.append("-" * 64)
    for attr, label, _ in HIST_METRICS:
        data = np.array([getattr(s, attr) for s in samples])
        lines.append(
            f"{label:<24} "
            f"{float(np.mean(data)):>10.4f} "
            f"{float(np.std(data)):>10.4f} "
            f"{float(np.min(data)):>10.4f} "
            f"{float(np.max(data)):>10.4f}"
        )
    lines.append("")
    # Métricas extras úteis
    extra_metrics = [
        ("room_count", "Salas (nós)"),
        ("edge_count", "Corredores (arestas)"),
        ("loops_added", "Loops adicionais"),
        ("door_count", "Portas"),
        ("total_enemies", "Inimigos"),
        ("total_treasures", "Tesouros"),
        ("total_traps", "Armadilhas"),
        ("total_items", "Itens"),
        ("unique_templates_used", "Templates únicos"),
        ("generation_time_ms", "Tempo (ms)"),
    ]
    lines.append(f"{'Métrica':<24} {'média':>10} {'desv':>10} {'min':>10} {'max':>10}")
    lines.append("-" * 64)
    for attr, label in extra_metrics:
        data = np.array([getattr(s, attr) for s in samples])
        lines.append(
            f"{label:<24} "
            f"{float(np.mean(data)):>10.2f} "
            f"{float(np.std(data)):>10.2f} "
            f"{float(np.min(data)):>10.2f} "
            f"{float(np.max(data)):>10.2f}"
        )

    with open(output_path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print(f"  salvou {output_path}")
