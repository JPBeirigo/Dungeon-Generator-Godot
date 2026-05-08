# Sistema de Geração Procedural de Conteúdo Aplicado a Jogos 2D

**TCC — Engenharia de Computação — UNAERP 2025**
João Pedro Ferreira Beirigo
Orientador: Prof. Me. Fernando Marco Perez Campos

---

## Visão geral

Protótipo do gerador procedural híbrido descrito na monografia. Combina três famílias de técnicas discutidas na revisão de literatura:

- **BSP (Binary Space Partitioning)** — particionamento espacial macro (seção 2.2.1)
- **Templates/Prefabs de salas** — vocabulário do designer (seção 2.3.3)
- **Teoria dos Grafos (MST + loops)** — conectividade lógica (seção 3.4)

## Como abrir o projeto

1. Instale a **Godot Engine 4.5** em [godotengine.org](https://godotengine.org/).
2. Abra a Godot e clique em **Importar**.
3. Selecione o arquivo `project.godot` dentro desta pasta.
4. Clique em **Importar & Editar**.
5. Pressione **F5** (ou o botão Play) para executar.

## Controles

| Tecla        | Ação                               |
|--------------|------------------------------------|
| **Espaço**   | Regenerar dungeon                  |
| **F1**       | Alternar sobreposição do grafo     |
| Botão "Gerar"| Gera com parâmetros do painel      |
| Campo Seed   | Vazio = aleatório; texto = hash    |

## Estrutura do código

```
dungeon_generator/
├── project.godot                # Configuração do projeto Godot 4.5
├── icon.svg                     # Ícone do projeto
├── scenes/
│   └── Main.tscn                # Cena principal com a UI montada
└── scripts/
    ├── Config.gd                # Autoload — constantes, enums, cores
    ├── Room.gd                  # Classe da sala (nó do grafo)
    ├── BSPNode.gd               # Árvore de particionamento binário
    ├── RoomTemplate.gd          # Template / prefab de sala
    ├── TemplateLibrary.gd       # Repositório do vocabulário
    ├── DungeonGraph.gd          # Grafo de conectividade (MST + loops)
    ├── DungeonGenerator.gd      # Pipeline principal da geração
    ├── DungeonRenderer.gd       # Módulo de visualização
    └── Main.gd                  # Orquestrador da UI
```

A arquitetura segue os três módulos descritos na **Figura 2** da monografia:

1. **Módulo estrutural** — `BSPNode.gd` + `DungeonGraph.gd` criam o esqueleto lógico.
2. **Módulo de montagem** — `TemplateLibrary.gd` + `RoomTemplate.gd` + `DungeonGenerator.gd` instanciam os templates.
3. **Módulo de renderização/métricas** — `DungeonRenderer.gd` + `Main.gd` exibem e avaliam.

## Pipeline de geração

Implementa o fluxo da **Figura 3** da monografia:

```
Seed → BSP → Seleção de Salas → Conectividade → População Semântica
```

1. **Inicialização** — Configura a RNG com a seed (determinismo).
2. **BSP** — Divide recursivamente o retângulo do mapa em subáreas.
3. **Seleção de salas** — Para cada folha, escolhe um template compatível.
4. **Conectividade** — MST (Prim) conecta todas as salas; loops adicionais adicionam ciclos.
5. **Corredores** — Escavação em L com portas onde cruzam paredes.
6. **População semântica** — Posiciona entrada, boss (mais distante) e distribui tipos.

## Parâmetros (seção 3.4.2)

| Parâmetro          | Descrição                                                     | Padrão |
|--------------------|---------------------------------------------------------------|--------|
| `seed`             | Semente do gerador pseudoaleatório                            | aleatório |
| `map_size`         | Largura × altura em células                                   | 80×50  |
| `min_room_size`    | Dimensão mínima de uma sala                                   | 6      |
| `max_room_size`    | Dimensão máxima de uma sala                                   | 14     |
| `min_partition`    | Dimensão mínima de uma folha do BSP                           | 10     |
| `max_bsp_depth`    | Profundidade máxima da árvore BSP                             | 5      |
| `loop_probability` | Chance (0–1) de criar arestas extras além da MST              | 0.15   |

## Métricas calculadas (seções 2.5 e 3.7)

Todas exibidas em tempo real no painel lateral direito:

- **Conectividade** — flag booleana (DFS) + razão arestas/arestas_máx.
- **Navegabilidade** — profundidade máxima e média via BFS.
- **Densidade de conteúdo** — razão chão/corredor sobre total.
- **Diversidade (entropia)** — entropia de Shannon sobre tipos de sala.
- **Rejogabilidade** — quantidade de loops adicionais e grau médio.
- **Tempo de geração** — em milissegundos.

## Próximos passos sugeridos

- Integração com `TileMap` + atlas de tiles para renderização "jogável".
- Controle de agentes via A* sobre o grafo de navegação.
- Exportação de métricas em CSV para análise estatística (ERA).
- Persistência de templates em JSON editáveis fora do código.
- Testes automatizados com o framework GUT.
