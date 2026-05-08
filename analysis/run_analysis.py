#!/usr/bin/env python3
"""
Ferramenta de análise de dungeons exportadas — TCC UNAERP 2025.

Lê um diretório de arquivos JSON exportados pelo gerador e produz:
  - Análise ERA (3 scatter plots com regressão linear)
  - Histogramas de distribuição das 6 métricas principais
  - Análise de tempo de geração
  - Cobertura da biblioteca de templates
  - CSV com todas as métricas (para análises ad-hoc)
  - Resumo estatístico em texto

Uso:
    python run_analysis.py <pasta_com_jsons> [--output PASTA_SAIDA]

Exemplo:
    python run_analysis.py ./dungeons_lote/ --output ./resultados/

A pasta de entrada deve conter os JSONs gerados pela função
"📦 Exportar lote para análise…" do programa principal.
"""
from __future__ import annotations
import argparse
import csv
import os
import sys

# Permite execução tanto direta quanto como módulo
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from metrics import load_batch, metrics_to_dict_list
from analysis_era import plot_era, plot_era_combined
from analysis_histograms import plot_histograms, write_summary_stats
from analysis_time import plot_generation_time
from analysis_templates import plot_template_coverage, plot_room_type_distribution


def write_csv(samples: list, output_path: str) -> None:
    """Salva todos os dados em CSV para análises customizadas (Excel etc)."""
    if not samples:
        return
    rows = metrics_to_dict_list(samples)
    fieldnames = list(rows[0].keys())
    with open(output_path, "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(rows)
    print(f"  salvou {output_path}")


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Análise estatística de dungeons exportadas"
    )
    parser.add_argument(
        "input_dir",
        help="Pasta contendo arquivos *.json exportados pelo gerador"
    )
    parser.add_argument(
        "--output", "-o",
        default="./analysis_output",
        help="Pasta de saída para gráficos e CSV (padrão: ./analysis_output)"
    )
    parser.add_argument(
        "--skip", choices=["era", "histograms", "time", "templates"],
        action="append", default=[],
        help="Pula uma análise específica (pode ser repetido)"
    )
    args = parser.parse_args()

    if not os.path.isdir(args.input_dir):
        print(f"Erro: '{args.input_dir}' não é uma pasta válida")
        return 1

    print(f"Carregando JSONs de {args.input_dir}…")
    samples = load_batch(args.input_dir)
    if not samples:
        print("Nenhum arquivo JSON válido encontrado.")
        return 1
    print(f"  {len(samples)} dungeons carregadas\n")

    os.makedirs(args.output, exist_ok=True)

    # CSV completo (sempre gerado)
    print("Gerando CSV…")
    write_csv(samples, os.path.join(args.output, "metrics.csv"))

    # Resumo estatístico (sempre gerado)
    print("\nGerando resumo estatístico…")
    write_summary_stats(samples, os.path.join(args.output, "summary.txt"))

    # ERA
    if "era" not in args.skip:
        print("\nGerando análise ERA…")
        era_dir = os.path.join(args.output, "era")
        plot_era(samples, era_dir)
        plot_era_combined(samples, os.path.join(args.output, "era_combined.png"))

    # Histogramas
    if "histograms" not in args.skip:
        print("\nGerando histogramas…")
        plot_histograms(samples, os.path.join(args.output, "histograms.png"))

    # Tempo
    if "time" not in args.skip:
        print("\nGerando análise de tempo…")
        plot_generation_time(samples, os.path.join(args.output, "generation_time.png"))

    # Templates
    if "templates" not in args.skip:
        print("\nGerando análise de templates…")
        plot_template_coverage(samples,
                               os.path.join(args.output, "template_coverage.png"))
        plot_room_type_distribution(
            samples, os.path.join(args.output, "room_type_distribution.png"))

    print(f"\nConcluído. Saída em: {os.path.abspath(args.output)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
