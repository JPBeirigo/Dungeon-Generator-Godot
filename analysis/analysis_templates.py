"""
Análise de cobertura da biblioteca de templates.

Conta quantas vezes cada template foi usado ao longo de N gerações e
plota um gráfico de barras horizontal. Identifica:
- Templates dominantes (peso muito alto)
- Templates esquecidos (nunca usados)
- Distribuição por tipo semântico
"""
from __future__ import annotations
import os
from collections import Counter

import matplotlib.pyplot as plt
import numpy as np

from metrics import DungeonMetrics


# Mapeia prefixos de template_id para tipos semânticos (e cores)
TYPE_PREFIX_TO_COLOR = {
    "combat":   "tab:red",
    "treasure": "tab:olive",
    "puzzle":   "tab:purple",
    "rest":     "tab:cyan",
    "entrance": "tab:green",
    "boss":     "tab:brown",
}


def _classify_template(template_id: str) -> str:
    """Detecta o tipo semântico pelo prefixo do template_id."""
    for prefix in TYPE_PREFIX_TO_COLOR:
        if template_id.startswith(prefix):
            return prefix
    return "other"


def plot_template_coverage(samples: list[DungeonMetrics], output_path: str) -> None:
    """Gráfico de barras horizontal mostrando uso de cada template,
    agrupado e colorido por tipo semântico."""
    counter: Counter = Counter()
    for s in samples:
        for tid, count in s.template_counts.items():
            counter[tid] += count

    if not counter:
        print("  [aviso] nenhum template_id encontrado nos samples")
        return

    # Ordena: primeiro por tipo, depois por contagem (decrescente)
    items = sorted(counter.items(),
                   key=lambda kv: (_classify_template(kv[0]), -kv[1]))
    template_ids = [it[0] for it in items]
    counts = [it[1] for it in items]
    colors = [TYPE_PREFIX_TO_COLOR.get(_classify_template(tid), "gray")
              for tid in template_ids]

    # Altura dinâmica: 0.32" por barra para legibilidade
    fig_h = max(6.0, 0.32 * len(template_ids))
    fig, ax = plt.subplots(figsize=(11, fig_h), dpi=120)

    bars = ax.barh(range(len(template_ids)), counts, color=colors,
                   alpha=0.85, edgecolor="white", linewidth=0.5)
    ax.set_yticks(range(len(template_ids)))
    ax.set_yticklabels(template_ids, fontsize=9, family="monospace")
    ax.invert_yaxis()  # primeiro item no topo
    ax.set_xlabel("Total de usos em %d dungeons" % len(samples), fontsize=11)
    ax.set_title("Cobertura da biblioteca de templates", fontsize=13,
                 fontweight="bold")
    ax.grid(True, alpha=0.3, axis="x")

    # Anotação com contagem em cada barra
    max_count = max(counts) if counts else 1
    for bar, count in zip(bars, counts):
        ax.text(bar.get_width() + max_count * 0.01,
                bar.get_y() + bar.get_height() / 2,
                str(count), va="center", fontsize=9)

    # Legenda de cores por tipo semântico (fora do plot, à direita)
    legend_handles = [
        plt.Rectangle((0, 0), 1, 1, color=color, alpha=0.85, label=label)
        for label, color in TYPE_PREFIX_TO_COLOR.items()
    ]
    ax.legend(handles=legend_handles,
              loc="upper left", bbox_to_anchor=(1.02, 1.0),
              fontsize=10, title="Tipo de sala", title_fontsize=10,
              borderaxespad=0.)

    fig.tight_layout()
    fig.savefig(output_path, bbox_inches="tight")
    plt.close(fig)
    print(f"  salvou {output_path}")


def plot_room_type_distribution(samples: list[DungeonMetrics],
                                  output_path: str) -> None:
    """Distribuição média de tipos de sala por dungeon (barras simples)."""
    # Agrega contagens médias por tipo
    totals: Counter = Counter()
    for s in samples:
        for t, c in s.room_type_counts.items():
            totals[t] += c

    if not totals:
        return

    types = sorted(totals.keys())
    avgs = [totals[t] / len(samples) for t in types]
    colors = [TYPE_PREFIX_TO_COLOR.get(t, "gray") for t in types]

    fig, ax = plt.subplots(figsize=(8, 5), dpi=120)
    bars = ax.bar(types, avgs, color=colors, alpha=0.85,
                  edgecolor="white", linewidth=0.5)
    for bar, val in zip(bars, avgs):
        ax.text(bar.get_x() + bar.get_width() / 2,
                bar.get_height() + max(avgs) * 0.01,
                f"{val:.2f}", ha="center", fontsize=10)
    ax.set_ylabel("Salas por dungeon (média)", fontsize=11)
    ax.set_title(f"Distribuição média de tipos de sala — {len(samples)} dungeons",
                 fontsize=12, fontweight="bold")
    ax.grid(True, alpha=0.3, axis="y")

    fig.tight_layout()
    fig.savefig(output_path, bbox_inches="tight")
    plt.close(fig)
    print(f"  salvou {output_path}")
