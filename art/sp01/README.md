# SP01 • Maquete do Centro

Estudo visual para o corredor do TRAMPO. A base é o circuito de teste de cerca de 176 × 296 m com quatro quadras e desnível de 10 m. As vias são esquemáticas. O traçado do Centro e os endereços reais ainda estão em aberto. Cine Aurora, Galeria do Sol, Torre do Vale, Edifício Onda e Viaduto da Colina são obras fictícias. O viaduto fica além da barreira norte e não recebe tráfego.

## Abrir

- **Blender 5.3** — abra [SP01.blend](SP01.blend). Os edifícios são malhas editáveis por lote. Selecione uma coleção para isolar uma quadra. A vista sólida usa a cor por vértice Tint. A câmera ativa é Avenida. Para renderizar outra vista, selecione a câmera na coleção Estúdio e use Ctrl + Num 0.
- **Godot 4.8** — importe [glb/project.godot](glb/project.godot) como projeto separado. Abra [SP01.tscn](glb/SP01.tscn) e use F5. Espaço ou setas alternam as sete vistas. Arraste o mouse com o botão esquerdo e use WASD para voar, Q/E para descer/subir e Shift para acelerar. Esc fecha a inspeção.
- **Imagens** — [avenida](vistas/Avenida.png), [esquina do cinema](vistas/Aurora.png), [galeria](vistas/Galeria.png), [viaduto](vistas/Viaduto.png), [edifício curvo](vistas/Curva.png), [centro](vistas/Centro.png), [conjunto](vistas/Conjunto.png) e [planta](vistas/Planta.png). As duas últimas isolam o circuito. As imagens são renders do Blender.

O arquivo .gdignore separa este diretório da importação automática no projeto principal. A câmera e o sol da maquete só existem para revisão. Nada aqui altera a partida, a física ou o APK.

## Integração com o jogo

O eixo norte da maquete é −Z no Godot e +Y no Blender. Uma unidade vale um metro. O centro do cruzamento é a origem. Cada GLB entra em (0,0,0), rotação zero e escala 1. Os objetos internos já estão posicionados. Os pivôs e os setores estão em [inventario.json](inventario.json).

| Arquivo | Uso |
|---|---|
| noroeste.glb, nordeste.glb, sudoeste.glb e sudeste.glb | 11 edifícios por quadra. Para o primeiro teste, experimente nordeste, onde fica o cinema. |
| entorno.glb | 56 edifícios de borda e viaduto ao norte |
| horizonte.glb | Silhuetas de fundo e Edifício Onda, opcionais |
| pista.glb | Piso de referência, calçadas, mosaicos, pintura, barreiras e rampa |
| estudo.glb | Figuração estática para visualizar árvores, placas, postes, fios, canteiros e semáforos |

Para trabalhar no aplicativo, copie somente os GLBs escolhidos para uma pasta importável do jogo. Use os quatro setores no lugar das representações visuais correspondentes de tower() em world/blockout.gd. Preserve a parte que escreve as faces de colisão e a malha de rodagem existente. Os objetos com frente curva ou saliências, em especial a esquina do cinema, precisam de revisão de contorno antes de substituir os colisores. Evite desenhar as duas versões sobrepostas. Não some pista.glb às ruas existentes nem estudo.glb ao mobiliário dinâmico de world/layout.gd. A placa de direção é provisória.

As cores são armazenadas em COLOR_0. O conjunto usa materiais de superfície fosca e vidro opaco. Não há texturas externas, sinais com lógica, veículos ou personagens no modelo. Para produção faltam UVs e materiais finais, simplificação e aferição de LOD, revisão das colisões de fachada e medição de desempenho em aparelhos. Os GLBs são recursos da build.

## Reproduzir

Execute na raiz do repositório. O gerador recompõe SP01.blend e os GLBs usando a captura em src/survey.json. Salve edições manuais em outro nome antes de gerar de novo.

```sh
/Applications/Blender.app/Contents/MacOS/Blender --background --factory-startup --python-exit-code 1 --python art/sp01/src/build.py -- all
tools/godot --headless --path art/sp01/glb --import
tools/godot --headless --path art/sp01/glb -s verify.gd
tools/godot --path art/sp01/glb
```

Sem o argumento all, o Blender apenas salva o modelo, inventário e exportações. Com draft Avenida, só renderiza a prévia reduzida da avenida e substitui o PNG correspondente. Para recapturar um traçado alterado, execute `tools/godot --headless -s art/sp01/src/survey.gd` e revise as mudanças em src/survey.json antes da regeneração. A captura lê ruas, lotes, limites e posições de objetos. A rampa e o perfil vertical seguem as medidas desta versão do circuito e exigem conferência se a topografia mudar.

O teste verify.gd instancia a cena, confere cores de vértice, materiais, escala e pivôs com tolerância de 1 mm e alterna câmeras. Conta a malha de maior detalhe, não o número de triângulos visíveis por quadro.
