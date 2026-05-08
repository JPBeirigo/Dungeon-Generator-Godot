"""
Análise do Espaço Expressivo (ERA) — Smith & Whitehead (2010).

Plota 3 scatter plots com regressão linear sobreposta, calculando o
coeficiente de Pearson (r) e R² para cada par de métricas.
"""
from __future__ import annotations
import os

import matplotlib.pyplot as plt
import numpy as np

from metrics import DungeonMetrics


# Configuração dos 3 plots de ERA: (x_attr, y_attr, x_label, y_label, title, color)
ERA_PLOTS = [
    ("linearity", "leniency",
     "Linearidade", "Leniência",
     "Linearidade × Leniência", "tab:blue"),
    ("connectivity", "avg_depth",
     "Conectividade", "Profundidade média",
     "Conectividade × Profundidade média", "tab:orange"),
    ("density", "entropy",
     "Densidade", "Entropia (bits)",
     "Densidade × Entropia", "tab:green"),
]


def _linear_regression(x: np.ndarray, y: np.ndarray) -> tuple[float, float, float]:
    """Mínimos quadrados. Retorna (a, b, r) onde y = a*x + b."""
    if len(x) < 2 or np.var(x) < 1e-9:
        return 0.0, 0.0, 0.0
    a, b = np.polyfit(x, y, 1)
    r = float(np.corrcoef(x, y)[0, 1])
    return float(a), float(b), r


def plot_era(samples: list[DungeonMetrics], output_dir: str) -> None:
    """Gera 3 PNGs (um por par de métricas) na pasta indicada."""
    os.makedirs(output_dir, exist_ok=True)

    for x_attr, y_attr, x_label, y_label, title, color in ERA_PLOTS:
        x = np.array([getattr(s, x_attr) for s in samples])
        y = np.array([getattr(s, y_attr) for s in samples])

        fig, ax = plt.subplots(figsize=(8, 6), dpi=120)
        ax.scatter(x, y, alpha=0.55, color=color, s=30,
                   edgecolors="white", linewidths=0.5,
                   label=f"{len(samples)} dungeons")

        # Regressão linear
        a, b, r = _linear_regression(x, y)
        if abs(a) > 0 or abs(b) > 0:
            x_line = np.array([x.min(), x.max()])
            y_line = a * x_line + b
            ax.plot(x_line, y_line, color="crimson", linewidth=2.0,
                    linestyle="--", alpha=0.85,
                    label=f"y = {a:.3f}·x + {b:.3f}")

        # Anotação com r e R²
        ax.text(0.97, 0.03,
                f"r = {r:.3f}\nR² = {r * r:.3f}",
                transform=ax.transAxes,
                ha="right", va="bottom",
                fontsize=11,
                bbox=dict(boxstyle="round,pad=0.4",
                          facecolor="white", edgecolor="gray", alpha=0.9))

        ax.set_xlabel(x_label, fontsize=12)
        ax.set_ylabel(y_label, fontsize=12)
        ax.set_title(title, fontsize=13, fontweight="bold")
        ax.grid(True, alpha=0.3)
        ax.legend(loc="best", fontsize=10)

        fig.tight_layout()
        out_path = os.path.join(output_dir, f"era_{x_attr}_vs_{y_attr}.png")
        fig.savefig(out_path)
        plt.close(fig)
        print(f"  salvou {out_path}  (r = {r:+.3f})")


def plot_era_combined(samples: list[DungeonMetrics], output_path: str) -> None:
    """Gera uma única figura com os 3 plots empilhados horizontalmente.
    Útil para inserir lado a lado na monografia."""
    fig, axes = plt.subplots(1, 3, figsize=(18, 5.5), dpi=120)

    for idx, (x_attr, y_attr, x_label, y_label, title, color) in enumerate(ERA_PLOTS):
        ax = axes[idx]
        x = np.array([getattr(s, x_attr) for s in samples])
        y = np.array([getattr(s, y_attr) for s in samples])

        ax.scatter(x, y, alpha=0.55, color=color, s=22,
                   edgecolors="white", linewidths=0.4)
        a, b, r = _linear_regression(x, y)
        if abs(a) > 0 or abs(b) > 0:
            x_line = np.array([x.min(), x.max()])
            ax.plot(x_line, a * x_line + b, color="crimson",
                    linewidth=1.8, linestyle="--", alpha=0.85)

        ax.text(0.97, 0.03,
                f"r = {r:.3f}\nR² = {r * r:.3f}",
                transform=ax.transAxes, ha="right", va="bottom", fontsize=10,
                bbox=dict(boxstyle="round,pad=0.3",
                          facecolor="white", edgecolor="gray", alpha=0.9))
        ax.set_xlabel(x_label, fontsize=11)
        ax.set_ylabel(y_label, fontsize=11)
        ax.set_title(title, fontsize=12, fontweight="bold")
        ax.grid(True, alpha=0.3)

    fig.suptitle("Análise do Espaço Expressivo (ERA) — %d dungeons" % len(samples),
                 fontsize=13, fontweight="bold", y=1.02)
    fig.tight_layout()
    fig.savefig(output_path, bbox_inches="tight")
    plt.close(fig)
    print(f"  salvou {output_path}")
