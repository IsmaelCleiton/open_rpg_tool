import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'dart:async'; // Importado para usar Timer

// --- MODELO DE DADOS ---

/// Classe que representa um item no inventário.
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
const double _kSidebarWidth = 240; // Largura da barra lateral
const double _kBreakpoint = 600; // Ponto de interrupção para layout responsivo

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
  // Lista inicial de itens no grid do inventário.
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

  // Lista de Itens armazenados na barra lateral.
  final List<InventoryItem> _stashedItems = [];

  InventoryItem? _draggingItem;
  (int?, int?, bool)? _dropPreview;
  bool _hasRotatedInCurrentDrag = false;
  // Offset onde o clique ocorreu dentro do item (para centralizar o drag visual)
  Offset _dragStartOffset = Offset.zero;

  final GlobalKey _fabKey = GlobalKey();
  final GlobalKey _inventoryKey = GlobalKey();

  @override
  void dispose() {
    super.dispose();
  }

  /// Exibe uma SnackBar para feedback ao usuário.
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
    int targetSizeW,
    int targetSizeH,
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
      // Se o item que estamos checando está na lista principal, ignoramos ele mesmo.
      // Se o item vem do stash, ele não estará aqui, e esta condição será pulada,
      // o que significa que o item do stash é checado contra TODOS no inventário.
      if (item.id == targetItem.id) continue;

      int existingSizeW = item.baseSizeW;
      int existingSizeH = item.baseSizeH;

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
    if (_draggingItem == null || _hasRotatedInCurrentDrag) {
      if (_draggingItem != null) {
        _showFeedbackMessage(
          context,
          'Rotação já realizada. Solte e arraste novamente para rodar.',
          isError: true,
        );
      }
      return;
    }

    final item = _draggingItem!;

    // Se o item não está no grid, não temos uma posição de grid atual
    int currentGridX = item.position.dx.round();
    int currentGridY = item.position.dy.round();
    if (_inventoryItems.contains(item)) {
      currentGridX = (item.position.dx / _kCellSize).round();
      currentGridY = (item.position.dy / _kCellSize).round();
    }

    // Atualiza o estado
    setState(() {

      // MANTÉM o ângulo ATUALIZADO para a rotação visual PERSISTENTE 0
      item.rotationAngle = (item.rotationAngle + math.pi / 2.0) % (2 * math.pi);

      _hasRotatedInCurrentDrag = true;

      // Se o item estava no inventário, reajusta a posição ao grid
      if (_inventoryItems.contains(item)) {
        item.position = Offset(
          currentGridX * _kCellSize,
          currentGridY * _kCellSize,
        );
      }

      // Recalcula o preview - O cálculo de preview será feito em onDragUpdate
      //_dropPreview = null;
    });
  }

  /// Armazena a posição local do clique no item.
  void _updateDragStartOffset(Offset localPosition) {
    _dragStartOffset = localPosition;
  }

  /// Calcula a posição no grid e verifica a validade da colisão para a pré-visualização.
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

    // Calcula a posição global do canto superior esquerdo do ITEM
    final Offset itemTopLeftGlobal = pointerGlobalPosition - _dragStartOffset;

    final Offset itemRelativePosition =
        itemTopLeftGlobal - inventoryGlobalPosition;

    // Arredonda para a célula mais próxima do grid (Snap to Grid)
    int newGridX = (itemRelativePosition.dx / _kCellSize).round();
    int newGridY = (itemRelativePosition.dy / _kCellSize).round();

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
  void _handleItemDrop(InventoryItem item) {
    final (newGridX, newGridY, isValid) = _dropPreview ?? (null, null, false);

    // Atualiza o estado para resetar o arrasto e (se válido) atualizar a posição
    setState(() {
      _draggingItem = null;
      _dropPreview = null;
      _dragStartOffset = Offset.zero;
      _hasRotatedInCurrentDrag = false;

      if (newGridX == null || !isValid) {
        _showFeedbackMessage(
          context,
          'Colisão! O item não pode ser solto nesta posição.',
          isError: true,
        );
      } else {
        // Tenta remover da lista stashed. Se conseguir, o item estava arquivado.
        bool wasStashed = _stashedItems.remove(item);

        if (wasStashed) {
          // Se estava arquivado, adiciona ao inventário principal.
          _inventoryItems.add(item);
        }

        // Posição válida: atualiza a posição
        item.position = Offset(newGridX! * _kCellSize, newGridY! * _kCellSize);

        _showFeedbackMessage(
          context,
          wasStashed
              ? '${item.name} movido para o inventário!'
              : '${item.name} reposicionado com sucesso!',
        );
      }
    });
  }

  /// Lógica para armazenar (stashing) um item na barra lateral.
  void _handleStashItem(InventoryItem item) {
    setState(() {
      _inventoryItems.removeWhere((i) => i.id == item.id);
      _stashedItems.add(item);
      _draggingItem = null;
      _dragStartOffset = Offset.zero;
      _dropPreview = null;
      _hasRotatedInCurrentDrag = false;

      _showFeedbackMessage(
        context,
        '${item.name} movido para a barra lateral!',
      );
    });

    // Fecha o Drawer (apenas se estiver em modo mobile)
    if (MediaQuery.of(context).size.width <= _kBreakpoint) {
      Navigator.of(context).pop();
    }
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

  /// Constrói o visual do item sendo arrastado (Feedback)
  Widget _buildDragFeedback(InventoryItem item) {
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

    return Transform.translate(
      offset: -_dragStartOffset,
      child: Transform.scale(
        scale: 0,
        child: Transform.rotate(
          angle: item.rotationAngle,
          alignment: FractionalOffset.center,
          child: itemContent,
        ),
      ),
    );
  }

  /// Constrói o item individual no inventário (Draggable/Positioned).
  Widget _buildInventoryItem(InventoryItem item) {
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
      child: Transform.rotate(
        angle: item.rotationAngle,
        alignment: FractionalOffset.center, 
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
      ),
    );

    return Positioned(
      left: item.position.dx,
      top: item.position.dy,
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
              _hasRotatedInCurrentDrag = false;
            });
          },
          onDragUpdate: (details) {
            if (_draggingItem?.id != item.id) return;

            // Lógica de Rotação (ao sobrevoar o FAB)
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

              final Offset pointerGlobalPosition =
                  details.globalPosition + _dragStartOffset;

              if (fabRect.contains(pointerGlobalPosition)) {
                _handleItemRotation();
              }
            }

            // Lógica de Pré-visualização de Drop
            setState(() {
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
                _hasRotatedInCurrentDrag = false;
              });
              _showFeedbackMessage(
                context,
                'Item retornou à posição original (solto fora do inventário).',
              );
            }
          },
          feedback: _buildDragFeedback(item),
          childWhenDragging: Transform.rotate(
            angle: item.rotationAngle,
            alignment: FractionalOffset.center,
            child: Container(
              width: itemWidth,
              height: itemHeight,
              decoration: BoxDecoration(
                color: Colors.white10,
                borderRadius: BorderRadius.circular(8.0),
                border: Border.all(
                  color: Colors.white30,
                  style: BorderStyle.solid,
                ),
              ),
            ),
          ),
          child: itemContent,
        ),
      ),
    );
  }

  /// Constrói o conteúdo da barra lateral (Lista de Itens Arquivados).
  Widget _buildStashedSidebar({required bool isWideScreen}) {
    return DragTarget<InventoryItem>(
      // DragTarget para arquivar itens do inventário principal.
      onWillAcceptWithDetails: (data) {
        // Só aceita se o item vier do inventário principal (não está na lista stashed)
        return _inventoryItems.contains(data.data);
      },
      onAcceptWithDetails: (details) {
        _handleStashItem(details.data);
      },
      builder: (context, candidateData, rejectedData) {
        bool isHovering = candidateData.isNotEmpty;

        final double? sidebarHeight = isWideScreen
            ? _kGridRows * _kCellSize + 50
            : null;

        return Container(
          width: _kSidebarWidth,
          height: sidebarHeight,
          margin: isWideScreen
              ? const EdgeInsets.only(left: 20)
              : EdgeInsets.zero,
          decoration: BoxDecoration(
            color: isHovering
                ? Colors.blueGrey.shade700
                : Colors.blueGrey.shade900,
            borderRadius: BorderRadius.circular(isWideScreen ? 12.0 : 0.0),
            border: Border.all(
              color: isHovering ? Colors.blue.shade400 : Colors.white12,
              width: 2,
            ),
            boxShadow: isWideScreen
                ? const [BoxShadow(color: Colors.black45, blurRadius: 8)]
                : null,
          ),
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Itens Armazenados',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                isHovering
                    ? 'SOLTE para arquivar'
                    : 'Arraste itens do inventário para cá. Arraste daqui para o inventário.',
                style: TextStyle(
                  color: isHovering ? Colors.blue.shade300 : Colors.white54,
                  fontSize: 12,
                ),
              ),
              const Divider(color: Colors.white24),
              Expanded(
                child: _stashedItems.isEmpty
                    ? Center(
                        child: Text(
                          'Nenhum item armazenado.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _stashedItems.length,
                        itemBuilder: (context, index) {
                          final item = _stashedItems[index];

                          // NOVO: Draggable para itens armazenados
                          return Draggable<InventoryItem>(
                            data: item,
                            onDragStarted: () {
                              setState(() {
                                _draggingItem = item;
                                _dropPreview = null;
                                _hasRotatedInCurrentDrag = false;
                                // Define um offset padrão (meio do item no grid) para o visual de arrasto
                                _dragStartOffset = Offset(
                                  item.baseSizeW * _kCellSize / 2,
                                  item.baseSizeH * _kCellSize / 2,
                                );
                              });
                              // Se estiver no modo mobile, fecha o drawer automaticamente ao iniciar o arrasto
                              if (!isWideScreen) {
                                Navigator.of(context).pop();
                              }
                            },
                            onDragUpdate: (details) {
                              // Se arrastando, atualiza a pré-visualização no grid
                              if (_draggingItem?.id == item.id) {
                                setState(() {
                                  _dropPreview = _calculateDropPreview(
                                    item,
                                    details.globalPosition,
                                  );
                                });
                              }
                            },
                            onDragEnd: (details) {
                              if (details.wasAccepted == false) {
                                setState(() {
                                  _draggingItem = null;
                                  _dropPreview = null;
                                  _dragStartOffset = Offset.zero;
                                  _hasRotatedInCurrentDrag = false;
                                });
                              }
                            },
                            feedback: _buildDragFeedback(item),
                            childWhenDragging: Container(
                              height: 50,
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white10,
                                borderRadius: BorderRadius.circular(8.0),
                              ),
                            ),
                            child: Card(
                              color: item.color.withOpacity(0.8),
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              child: ListTile(
                                title: Text(
                                  item.name,
                                  style: TextStyle(
                                    color: item.color.computeLuminance() > 0.5
                                        ? Colors.black
                                        : Colors.white,
                                  ),
                                ),
                                trailing: Icon(
                                  Icons.archive,
                                  color: item.color.computeLuminance() > 0.5
                                      ? Colors.black54
                                      : Colors.white54,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Constrói a área principal do inventário (Grid e Mensagem).
  Widget _buildInventoryArea(bool isWideScreen) {
    final double inventoryWidth = _kGridCols * _kCellSize;
    final double inventoryHeight = _kGridRows * _kCellSize;
    final bool isDragging = _draggingItem != null;

    final (gridX, gridY, isValid) = _dropPreview ?? (null, null, false);
    int? previewW, previewH;
    if (_draggingItem != null && gridX != null) {
      previewW = _draggingItem!.baseSizeW;
      previewH = _draggingItem!.baseSizeH;
    }

    return Column(
      mainAxisAlignment: isWideScreen
          ? MainAxisAlignment.start
          : MainAxisAlignment.center,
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
        // Container do Grid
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
            // DragTarget para receber drops do inventário ou do stash
            onWillAcceptWithDetails: (item) => true,
            onAcceptWithDetails: (details) {
              _handleItemDrop(details.data);
            },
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
                        alignment: FractionalOffset.center,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final double screenWidth = MediaQuery.of(context).size.width;
    final bool isWideScreen = screenWidth > _kBreakpoint;

    return Scaffold(
      backgroundColor: Colors.grey.shade900,
      appBar: AppBar(
        title: const Text(
          'Inventário de RPG',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.deepOrange.shade800,
        centerTitle: true,
        actions: isWideScreen
            ? null
            : [
                Builder(
                  builder: (context) {
                    return IconButton(
                      icon: const Icon(Icons.archive, color: Colors.white),
                      tooltip: 'Itens Arquivados',
                      onPressed: () {
                        Scaffold.of(context).openEndDrawer();
                      },
                    );
                  },
                ),
              ],
      ),

      endDrawer: isWideScreen
          ? null
          : Drawer(
              width: _kSidebarWidth,
              child: _buildStashedSidebar(isWideScreen: false),
            ),

      bottomNavigationBar: BottomAppBar(
        color: Colors.transparent,
        elevation: 0,
        child: Container(
          height: 60,
          color: Colors.grey.shade900.withOpacity(0.5),
          child: Center(
            child: FloatingActionButton.extended(
              key: _fabKey,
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
            ),
          ),
        ),
      ),

      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: isWideScreen
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildInventoryArea(isWideScreen),
                    _buildStashedSidebar(isWideScreen: true),
                  ],
                )
              : _buildInventoryArea(isWideScreen),
        ),
      ),
    );
  }
}
