import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'dart:async'; // Importado para usar Timer

// --- MODELO DE DADOS ---

/// Classe que representa um item no inventário.
/// baseSizeW e baseSizeH AGORA SÃO AS DIMENSÕES EFETIVAS DO ITEM.
class InventoryItem {
  final String id;
  Offset position; // Posição em pixels (x, y)
  int baseSizeW; // Largura EFETIVA em células do grid (MUTÁVEL)
  int baseSizeH; // Altura EFETIVA em células do grid (MUTÁVEL)
  double
  rotationAngle; // Ângulo em radianos (mantido AGORA TAMBÉM para a posição final)
  final Color color;
  final String name;

  InventoryItem({
    required this.id,
    required this.position,
    required this.baseSizeW,
    required this.baseSizeH,
    required this.color,
    this.rotationAngle = 0.0,
    this.name = 'Item',
  });
}

// --- CONFIGURAÇÕES DE LAYOUT ---
const double _kCellSize = 50.0; // Tamanho em pixels de cada célula do grid
const int _kGridCols = 8; // Número de colunas
const int _kGridRows = 10; // Número de linhas

void main() {
  runApp(const InventoryApp());
}

class InventoryApp extends StatelessWidget {
  const InventoryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Inventário RPG',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true),
      home: const InventoryScreen(),
    );
  }
}

// --- TELA PRINCIPAL (STATEFUL) ---

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  // Lista inicial de itens.
  final List<InventoryItem> _inventoryItems = [
    InventoryItem(
      id: 'sword',
      name: 'Espada Longa',
      position: Offset(0 * _kCellSize, 0 * _kCellSize),
      baseSizeW: 1,
      baseSizeH: 3,
      color: Colors.grey.shade700,
    ),
    InventoryItem(
      id: 'shield',
      name: 'Escudo Redondo',
      position: Offset(2 * _kCellSize, 0 * _kCellSize),
      baseSizeW: 2,
      baseSizeH: 2,
      color: Colors.blue.shade600,
    ),
    InventoryItem(
      id: 'potion',
      name: 'Poção de Cura',
      position: Offset(5 * _kCellSize, 0 * _kCellSize),
      baseSizeW: 1,
      baseSizeH: 1,
      color: Colors.red.shade400,
    ),
    InventoryItem(
      id: 'axe',
      name: 'Machado Pesado',
      position: Offset(0 * _kCellSize, 5 * _kCellSize),
      baseSizeW: 2,
      baseSizeH: 2,
      color: Colors.brown.shade700,
    ),
  ];

  InventoryItem? _draggingItem;

  // Variável de estado para a pré-visualização do drop: (gridX, gridY, isValid)
  (int?, int?, bool)? _dropPreview;

  // Flag para controlar se o item já foi rotacionado nesta sessão de arrasto
  bool _hasRotatedInCurrentDrag = false;

  // Armazena o offset de onde o usuário clicou/tocou no item
  Offset _dragStartOffset = Offset.zero;

  final GlobalKey _fabKey = GlobalKey();
  final GlobalKey _inventoryKey = GlobalKey();

  @override
  void dispose() {
    super.dispose();
  }

  /// Exibe uma SnackBar para feedback ao usuário (e evita usar alert()).
  void _showFeedbackMessage(
    BuildContext context,
    String message, {
    bool isError = false,
  }) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red.shade700 : Colors.green.shade600,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  /// Checa se o item alvo pode ser colocado na posição do grid (gridX, gridY)
  /// sem colidir com outros itens ou sair dos limites.
  bool _checkCollision(
    InventoryItem targetItem,
    int targetGridX,
    int targetGridY,
    int targetSizeW, // Dimensão do item que está sendo testado (nova)
    int targetSizeH, // Dimensão do item que está sendo testado (nova)
  ) {
    // 1. Checa limites
    if (targetGridX < 0 ||
        targetGridY < 0 ||
        targetGridX + targetSizeW > _kGridCols ||
        targetGridY + targetSizeH > _kGridRows) {
      return true; // Colisão de Limite
    }

    // 2. Checa sobreposição com outros itens
    for (var item in _inventoryItems) {
      // Ignora a colisão com o próprio item
      if (item.id == targetItem.id) continue;

      // Obtém o tamanho ATUAL do item existente para colisão
      int existingSizeW = item.baseSizeW;
      int existingSizeH = item.baseSizeH;

      // Converte a posição do item existente para coordenadas do grid
      int existingGridX = (item.position.dx / _kCellSize).round();
      int existingGridY = (item.position.dy / _kCellSize).round();

      // Verifica se há sobreposição
      bool overlapX =
          targetGridX < existingGridX + existingSizeW &&
          targetGridX + targetSizeW > existingGridX;

      bool overlapY =
          targetGridY < existingGridY + existingSizeH &&
          targetGridY + targetSizeH > existingGridY;

      if (overlapX && overlapY) {
        return true; // Colisão de Item
      }
    }
    return false; // Nenhuma colisão
  }

  /// Lógica para rotacionar o item em 90 graus (trocando W por H).
  void _handleItemRotation() {
    // 1. Checa se há item arrastando e se já rotacionou nesta sessão
    if (_draggingItem == null || _hasRotatedInCurrentDrag) {
      if (_draggingItem != null) {
        // Mensagem de feedback apenas se houver um item sendo arrastado
        _showFeedbackMessage(
          context,
          'Rotação já realizada. Solte e arraste novamente para rodar.',
          isError: true,
        );
      }
      return;
    }

    final item = _draggingItem!;

    // Posições atuais no grid
    int currentGridX = (item.position.dx / _kCellSize).round();
    int currentGridY = (item.position.dy / _kCellSize).round();

    // Atualiza o estado
    setState(() {
      // MANTÉM o ângulo ATUALIZADO para a rotação visual PERSISTENTE
      item.rotationAngle = (item.rotationAngle + math.pi / 2.0) % (2 * math.pi);

      // Marca que a rotação foi feita nesta sessão de arrasto
      _hasRotatedInCurrentDrag = true;

      // Reajusta a posição (Snap to Grid) - Garantindo alinhamento
      item.position = Offset(
        currentGridX * _kCellSize,
        currentGridY * _kCellSize,
      );

      // Atualiza o preview após a rotação
      // (Requer recalcular o preview com as novas dimensões e ângulo)
      final RenderBox inventoryRenderBox =
          _inventoryKey.currentContext!.findRenderObject() as RenderBox;
      // Precisamos da posição global do canto superior esquerdo do item para calcular o offset de drop correto
      final Offset itemGlobalPosition = inventoryRenderBox.localToGlobal(
        item.position,
      );

      // Passamos a posição global superior esquerda do item + offset de arrasto para calcular o preview
      final Offset itemTopLeftToPointer = itemGlobalPosition + _dragStartOffset;
      _dropPreview = _calculateDropPreview(item, itemTopLeftToPointer);
    });
  }

  /// Armazena a posição local do clique no item.
  void _updateDragStartOffset(Offset localPosition) {
    _dragStartOffset = localPosition;
  }

  /// Calcula a posição no grid e verifica a validade da colisão para a pré-visualização.
  /// O parâmetro é a posição global do PONTEIRO/DEDO, não do item.
  (int? gridX, int? gridY, bool isValid) _calculateDropPreview(
    InventoryItem item,
    Offset pointerGlobalPosition,
  ) {
    final RenderBox? inventoryRenderBox =
        _inventoryKey.currentContext?.findRenderObject() as RenderBox?;

    if (inventoryRenderBox == null) {
      return (null, null, false);
    }

    final Offset inventoryGlobalPosition = inventoryRenderBox.localToGlobal(
      Offset.zero,
    );

    // CRÍTICO: Calcula a posição global do canto superior esquerdo do ITEM
    // Subtraindo o offset de clique da posição do ponteiro.
    final Offset itemTopLeftGlobal = pointerGlobalPosition - _dragStartOffset;

    final Offset itemRelativePosition =
        itemTopLeftGlobal - inventoryGlobalPosition;

    // Arredonda para a célula mais próxima do grid (Snap to Grid)
    int newGridX = (itemRelativePosition.dx / _kCellSize).round();
    int newGridY = (itemRelativePosition.dy / _kCellSize).round();

    // Obtém as dimensões de colisão ATUAIS (baseSizeW/H - que já refletem a rotação)
    final collisionSizeW = item.baseSizeW;
    final collisionSizeH = item.baseSizeH;

    // 1. Checa limites (se estiver fora, é inválido)
    if (newGridX < 0 ||
        newGridY < 0 ||
        newGridX + collisionSizeW > _kGridCols ||
        newGridY + collisionSizeH > _kGridRows) {
      return (newGridX, newGridY, false); // Colisão de Limite
    }

    // 2. Checa sobreposição com outros itens
    final bool collision = _checkCollision(
      item,
      newGridX,
      newGridY,
      collisionSizeW,
      collisionSizeH,
    );

    return (newGridX, newGridY, !collision);
  }

  /// Lógica para aceitar o item no DragTarget (Inventário).
  // MUDANÇA: Removendo 'pointerGlobalPosition' e confiando no estado '_dropPreview'
  void _handleItemDrop(InventoryItem item) {
    // CRÍTICO: Usamos os valores da última pré-visualização calculada em onDragUpdate
    final (newGridX, newGridY, isValid) = _dropPreview ?? (null, null, false);

    // Atualiza o estado para resetar o arrasto e (se válido) atualizar a posição
    setState(() {
      _draggingItem = null;
      _dropPreview = null; // Limpa o preview
      _dragStartOffset = Offset.zero; // Reseta o offset de arrasto
      // O ângulo P E R S I S T E agora
      // Reseta a flag de rotação
      _hasRotatedInCurrentDrag = false;

      if (newGridX == null || !isValid) {
        // Se a posição final for inválida, exibe mensagem de colisão.
        _showFeedbackMessage(
          context,
          'Colisão! O item não pode ser solto nesta posição.',
          isError: true,
        );
      } else {
        // Posição válida: atualiza a posição USANDO O PREVIEW
        item.position = Offset(newGridX! * _kCellSize, newGridY! * _kCellSize);
        _showFeedbackMessage(
          context,
          '${item.name} reposicionado com sucesso!',
        );
      }
    });
  }

  // --- WIDGETS DE CONSTRUÇÃO ---

  /// Constrói o visual de cada célula para o fundo do grid.
  Widget _buildGridCell(int index) {
    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white12, width: 0.5),
      ),
    );
  }

  /// Constrói o item individual, usando Draggable.
  Widget _buildInventoryItem(InventoryItem item) {
    // O tamanho agora é calculado com base nas dimensões atuais (trocadas)
    final double itemWidth = item.baseSizeW * _kCellSize;
    final double itemHeight = item.baseSizeH * _kCellSize;

    Widget itemContent = Container(
      width: itemWidth,
      height: itemHeight,
      decoration: BoxDecoration(
        color: item.color,
        borderRadius: BorderRadius.circular(8.0),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
        border: Border.all(color: Colors.white70, width: 2),
      ),
      child: Center(
        child: Text(
          item.name,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: item.color.computeLuminance() > 0.5
                ? Colors.black
                : Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 10,
          ),
        ),
      ),
    );

    return Positioned(
      left: item.position.dx,
      top: item.position.dy,
      // GestureDetector para capturar o local exato do clique
      child: GestureDetector(
        onTapDown: (details) {
          _updateDragStartOffset(details.localPosition);
        },
        child: Draggable<InventoryItem>(
          data: item,
          onDragStarted: () {
            setState(() {
              _draggingItem = item;
              _dropPreview = null;
              // Reseta a flag de rotação no início de um novo arrasto
              _hasRotatedInCurrentDrag = false;
            });
          },
          onDragUpdate: (details) {
            if (_draggingItem?.id != item.id) return;

            // 1. Lógica de Rotação (instantânea ao sobrevoar o FAB)
            if (_fabKey.currentContext != null) {
              final RenderBox fabRenderBox =
                  _fabKey.currentContext!.findRenderObject() as RenderBox;
              final Offset fabPosition = fabRenderBox.localToGlobal(
                Offset.zero,
              );
              final Size fabSize = fabRenderBox.size;

              final Rect fabRect = Rect.fromLTWH(
                fabPosition.dx,
                fabPosition.dy,
                fabSize.width,
                fabSize.height,
              );

              // Usamos details.globalPosition para a posição do ponteiro
              final Offset pointerGlobalPosition =
                  details.globalPosition + _dragStartOffset;

              if (fabRect.contains(pointerGlobalPosition)) {
                _handleItemRotation();
              }
            }

            // 2. Lógica de Pré-visualização de Drop (sempre calcula para feedback)
            setState(() {
              // CRÍTICO: Usamos details.globalPosition para calcular a posição do preview
              _dropPreview = _calculateDropPreview(
                item,
                details.globalPosition,
              );
            });
          },
          onDragEnd: (details) {
            if (details.wasAccepted == false) {
              setState(() {
                _draggingItem = null;
                _dropPreview = null;
                _dragStartOffset = Offset.zero;
                // O ângulo P E R S I S T E
                // Reseta a flag de rotação após o retorno
                _hasRotatedInCurrentDrag = false;
              });
              _showFeedbackMessage(
                context,
                'Item retornou à posição original (solto fora do inventário).',
              );
            }
          },
          // Visual durante o arrasto (feedback)
          // Aplica Transform.translate para centralizar sob o dedo E
          feedback: Transform.translate(
            offset: -_dragStartOffset,
            child: Transform.scale(
              scale: 0, // Aumenta o tamanho para maior destaque
              // ADICIONADO: Transform.rotate para aplicar a rotação ao visual do feedback
              child: Transform.rotate(
                angle: item.rotationAngle,
                alignment: FractionalOffset.center,
                child:
                    itemContent, // Usamos itemContent (o Container não-rotacionado)
              ),
            ),
          ),
          // Visual quando está sendo arrastado (espaço vazio)
          childWhenDragging: Container(
            width: itemWidth,
            height: itemHeight,
            decoration: BoxDecoration(
              color: Colors.white10,
              borderRadius: BorderRadius.circular(8.0),
              // CORREÇÃO: Usando BorderStyle.solid como fallback para dashed
              border: Border.all(
                color: Colors.white30,
                style: BorderStyle.solid,
              ),
            ),
          ),
          // Visual normal do item (em sua posição)
          // ADICIONADO: Transform.rotate ao item em repouso
          child: Transform.rotate(
            angle: item.rotationAngle,
            alignment: FractionalOffset.center,
            child: itemContent,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double inventoryWidth = _kGridCols * _kCellSize;
    final double inventoryHeight = _kGridRows * _kCellSize;
    final bool isDragging = _draggingItem != null;

    // Obtém o preview para uso no builder
    final (gridX, gridY, isValid) = _dropPreview ?? (null, null, false);
    int? previewW, previewH;
    if (_draggingItem != null && gridX != null) {
      // Usa as dimensões base que são as dimensões efetivas
      previewW = _draggingItem!.baseSizeW;
      previewH = _draggingItem!.baseSizeH;
    }

    return Scaffold(
      backgroundColor: Colors.grey.shade900,
      appBar: AppBar(
        title: const Text(
          'Inventário de RPG',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.deepOrange.shade800,
        centerTitle: true,
      ),

      // BottomAppBar para ancorar o FAB
      bottomNavigationBar: BottomAppBar(
        color: Colors
            .transparent, // Transparente para não cobrir o conteúdo principal
        elevation: 0,
        child: Container(
          height: 60, // Altura para o BottomAppBar ocupar espaço
          color: Colors.grey.shade900.withOpacity(0.5),
          child: FloatingActionButton.extended(
            key: _fabKey, // Atribui a GlobalKey
            onPressed: _handleItemRotation,
            label: Text(
              _hasRotatedInCurrentDrag
                  ? 'Rotacionado (Novo Drag para girar)'
                  : 'Aproxime para Rotacionar',
            ),
            icon: const Icon(Icons.rotate_right),
            backgroundColor: _hasRotatedInCurrentDrag
                ? Colors.deepOrange.shade900
                : Colors.deepOrange,
            foregroundColor: Colors.white,
          ), // Fundo levemente visível
        ),
      ),

      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 20.0),
              child: Text(
                isDragging
                    ? 'ARRASTE O ITEM. VERIFIQUE A PRÉ-VISUALIZAÇÃO NO GRID.'
                    : 'Arraste para Mover.',
                style: TextStyle(
                  color: isDragging ? Colors.yellow.shade400 : Colors.white70,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            // Área Principal do Inventário
            Container(
              key: _inventoryKey,
              width: inventoryWidth,
              height: inventoryHeight,
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(12.0),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black,
                    blurRadius: 15.0,
                    spreadRadius: 2.0,
                  ),
                ],
              ),
              child: DragTarget<InventoryItem>(
                onWillAcceptWithDetails: (item) => true,

                onAcceptWithDetails: (details) {
                  // MUDANÇA: Agora passamos apenas o item, pois a posição final
                  // será lida do estado '_dropPreview'.
                  _handleItemDrop(details.data);
                },

                // Constrói o visual do inventário
                builder: (context, candidateData, rejectedData) {
                  return Stack(
                    children: [
                      // O Grid (visual)
                      GridView.builder(
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: _kGridCols,
                            ),
                        itemCount: _kGridCols * _kGridRows,
                        itemBuilder: (context, index) => _buildGridCell(index),
                        physics: const NeverScrollableScrollPhysics(),
                      ),

                      // Os Itens (Draggable/Positioned)
                      ..._inventoryItems.map(_buildInventoryItem).toList(),

                      // CRÍTICO: Pré-visualização do Drop
                      if (isDragging && gridX != null && previewW != null)
                        Positioned(
                          left: gridX! * _kCellSize,
                          top: gridY! * _kCellSize,
                          child: Transform.rotate(
                            angle: _draggingItem!.rotationAngle,
                            child: Container(
                              width: previewW! * _kCellSize,
                              height: previewH! * _kCellSize,
                              decoration: BoxDecoration(
                                color: isValid
                                    ? Colors.green.withOpacity(0.4)
                                    : Colors.red.withOpacity(0.5),
                                borderRadius: BorderRadius.circular(8.0),
                                border: Border.all(
                                  color: isValid
                                      ? Colors.green.shade200
                                      : Colors.red.shade200,
                                  width: 2,
                                ),
                              ),
                              child: Center(
                                child: Icon(
                                  isValid
                                      ? Icons.check_circle_outline
                                      : Icons.cancel_outlined,
                                  color: isValid
                                      ? Colors.green.shade900
                                      : Colors.red.shade900,
                                  size: 36,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
