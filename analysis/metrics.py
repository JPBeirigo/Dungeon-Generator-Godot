"""
Cálculo de métricas a partir de dungeons exportadas.

Lê arquivos JSON exportados pelo gerador e calcula as métricas usadas
nas análises (ERA, histogramas, etc.). Mantém compatibilidade com a
implementação interna do gerador (compute_era_metrics em GDScript) para
que os resultados sejam idênticos entre as duas vias.
"""
from __future__ import annotations
import json
import math
import os
from collections import deque
from dataclasses import dataclass, field
from typing import Any, Iterable


@dataclass
class DungeonMetrics:
    """Métricas calculadas para uma única dungeon."""
    seed: int
    map_width: int
    map_height: int
    generation_time_ms: int
    room_count: int
    edge_count: int
    loops_added: int
    avg_degree: float
    max_depth: int
    avg_depth: float
    connectivity: float
    floor_ratio: float
    corridor_ratio: float
    door_count: int
    total_enemies: int
    total_treasures: int
    total_traps: int
    total_items: int
    entropy: float
    unique_templates_used: int
    room_type_counts: dict[str, int] = field(default_factory=dict)
    template_counts: dict[str, int] = field(default_factory=dict)
    # Métricas derivadas
    linearity: float = 0.0
    leniency: float = 0.0
    density: float = 0.0


def load_dungeon(path: str) -> dict[str, Any]:
    """Lê um arquivo JSON exportado e retorna o dict raw."""
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


def find_shortest_path(rooms: list[dict], from_id: int, to_id: int) -> list[int]:
    """BFS no grafo de salas. Retorna lista de ids do caminho (inclusive
    início e fim), ou [] se não houver caminho."""
    if from_id == to_id:
        return [from_id]
    by_id = {r["id"]: r for r in rooms}
    if from_id not in by_id or to_id not in by_id:
        return []
    visited = {from_id}
    predecessor = {}
    queue = deque([from_id])
    found = False
    while queue:
        cur = queue.popleft()
        if cur == to_id:
            found = True
            break
        for adj in by_id[cur].get("connections", []):
            if adj not in visited:
                visited.add(adj)
                predecessor[adj] = cur
                queue.append(adj)
    if not found:
        return []
    path = [to_id]
    cursor = to_id
    while cursor in predecessor:
        cursor = predecessor[cursor]
        path.append(cursor)
    path.reverse()
    return path


def compute_metrics(data: dict[str, Any]) -> DungeonMetrics:
    """Computa todas as métricas para uma dungeon carregada.

    As fórmulas espelham as do GDScript (ERAAnalysis.compute_era_metrics).
    """
    md = data.get("metadata", {})
    st = data.get("statistics", {})
    rooms = data.get("rooms", [])

    seed = int(md.get("seed", 0))
    map_w = int(md.get("map_width", 0))
    map_h = int(md.get("map_height", 0))

    # Linearidade: comprimento do caminho crítico / total de salas
    entrance_id = next((r["id"] for r in rooms if r.get("type") == "entrance"), None)
    boss_id = next((r["id"] for r in rooms if r.get("type") == "boss"), None)
    linearity = 0.0
    if entrance_id is not None and boss_id is not None and rooms:
        path = find_shortest_path(rooms, entrance_id, boss_id)
        if path:
            linearity = max(0.0, min(1.0, len(path) / max(1, len(rooms))))

    # Leniência: 1 - (inimigos + 1.5*armadilhas) / floor_count, normalizado
    enemies = int(st.get("total_enemies", 0))
    traps = int(st.get("total_traps", 0))
    floor_ratio = float(st.get("floor_ratio", 0.0))
    total_cells = max(1, map_w * map_h)
    floor_cells = max(1, int(floor_ratio * total_cells))
    hostile_density = (enemies + traps * 1.5) / floor_cells
    leniency = max(0.0, min(1.0, 1.0 - hostile_density * 20.0))

    # Densidade: floor + corridor
    corridor_ratio = float(st.get("corridor_ratio", 0.0))
    density = max(0.0, min(1.0, floor_ratio + corridor_ratio))

    # Distribuição de tipos de sala (já vem nas estatísticas, mas pode estar vazia
    # em arquivos antigos — recomputamos a partir das salas)
    room_type_counts: dict[str, int] = {}
    for r in rooms:
        t = r.get("type", "unknown")
        room_type_counts[t] = room_type_counts.get(t, 0) + 1

    # Contagem de templates usados
    template_counts: dict[str, int] = {}
    for r in rooms:
        tid = r.get("template_id", "")
        if tid:
            template_counts[tid] = template_counts.get(tid, 0) + 1

    return DungeonMetrics(
        seed=seed,
        map_width=map_w,
        map_height=map_h,
        generation_time_ms=int(md.get("generation_time_ms", 0)),
        room_count=int(st.get("room_count", 0)),
        edge_count=int(st.get("edge_count", 0)),
        loops_added=int(st.get("loops_added", 0)),
        avg_degree=float(st.get("average_degree", 0.0)),
        max_depth=int(st.get("max_depth", 0)),
        avg_depth=float(st.get("average_depth", 0.0)),
        connectivity=float(st.get("connectivity_ratio", 0.0)),
        floor_ratio=floor_ratio,
        corridor_ratio=corridor_ratio,
        door_count=int(st.get("door_count", 0)),
        total_enemies=enemies,
        total_treasures=int(st.get("total_treasures", 0)),
        total_traps=traps,
        total_items=int(st.get("total_items", 0)),
        entropy=float(st.get("room_type_entropy_bits", 0.0)),
        unique_templates_used=int(st.get("unique_templates_used", 0)),
        room_type_counts=room_type_counts,
        template_counts=template_counts,
        linearity=linearity,
        leniency=leniency,
        density=density,
    )


def load_batch(directory: str) -> list[DungeonMetrics]:
    """Lê todos os arquivos *.json de um diretório e retorna a lista
    de métricas. Arquivos malformados são pulados com aviso."""
    samples: list[DungeonMetrics] = []
    files = sorted(f for f in os.listdir(directory) if f.endswith(".json"))
    for fname in files:
        path = os.path.join(directory, fname)
        try:
            data = load_dungeon(path)
            samples.append(compute_metrics(data))
        except (json.JSONDecodeError, OSError, KeyError) as e:
            print(f"  [aviso] {fname}: {e}")
    return samples


def metrics_to_dict_list(samples: Iterable[DungeonMetrics]) -> list[dict[str, Any]]:
    """Converte uma lista de DungeonMetrics em lista de dicts simples
    (para serialização em CSV)."""
    out = []
    for m in samples:
        d = {k: v for k, v in m.__dict__.items()
             if not isinstance(v, dict)}  # exclui room_type_counts e template_counts
        out.append(d)
    return out
