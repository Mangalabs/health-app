# Clima e alertas oficiais

Pesquisa feita em 16/12/2026. O clima é um complemento: o app continua sendo de autocuidado.

## 1. O que já existe no projeto

- App em Flutter (Riverpod) e servidor em NestJS. O app só fala com o nosso servidor.
- O pet é cabeça + corpo (20 expressões e 3 roupas por mascote) sobre um cenário 2000×1125.
- O humor do pet vem da rotina; `isNight` (22h–6h) faz ele dormir.

## 2. Fontes

### Escolhidas

| Fonte | Para quê | Como | Observação |
|---|---|---|---|
| **INMET** | Avisos meteorológicos | `apiprevmet3.inmet.gov.br/avisos/ativos` | Traz o código IBGE de cada município, severidade original, validade, riscos e instruções. É o serviço que o portal de avisos usa; o RSS/CAP do mesmo servidor autoriza reprodução citando a fonte. |
| **INMET** | Previsão oficial por município | `/previsao/{códigoIBGE}` | Manhã, tarde e noite nos dois primeiros dias. Não tem condição "agora". |
| **Defesa Civil (IDAP)** | Alertas à população | `idapfile.mdr.gov.br/idap/api/rss/cap` (CAP 1.2) | Feed público com alertas de defesas civis municipais, estaduais e do CENAD. |
| **Cemaden** | Risco de inundação e deslizamento | `painelalertas.cemaden.gov.br/wsAlertas2` | É o JSON do painel público. Aparece como **monitoramento**, separado dos alertas. |
| **IBGE** | Descobrir o município | malha municipal e lista de localidades | O ponto é comparado com os limites no nosso servidor; nenhum terceiro recebe a localização para isso. |
| **Open-Meteo** | Condições atuais, próximas horas e dias, sensação, UV | `api.open-meteo.com` | Estimativa de modelo (não é estação). Licença CC BY 4.0. **Grátis só para uso não comercial.** |

### Avaliadas e não usadas

- **Estações do INMET:** o endereço que testei para a estação mais próxima não existe mais; sem observação em tempo real.
- **CPTEC/INPE:** o serviço XML antigo respondeu com redirecionamento vazio. Não acrescenta nada ao INMET aqui.
- **Órgãos estaduais (FUNCEME, APAC, INEMA, SEMARH, SEMAS e outros):** não encontrei API pública documentada. A FUNCEME tem um endereço `api.funceme.br` com certificado inválido e o site da APAC não respondeu. Os alertas estaduais chegam pelo IDAP quando a defesa civil do estado o usa.
- **MET Norway:** alternativa gratuita inclusive para uso comercial, mas sem sensação térmica e sem chance de chuva no Brasil.
- **OpenWeatherMap, WeatherAPI, Tomorrow.io:** exigem chave e têm cota; sem ganho claro para este uso.

## 3. Defesa Civil Alerta (Cell Broadcast)

- Funciona no país todo desde 1º/10/2025, em celulares compatíveis com 4G ou 5G, sem cadastro.
- Dois tipos: **extremo** (sirene mesmo no silencioso) e **severo** (bipe).
- **Não há API** das mensagens de Cell Broadcast, e o app não tenta capturá-las.
- O que dá para consultar é o feed do IDAP. Ele pode não ter tudo o que vai por SMS ou Cell Broadcast, guarda cerca de 12 horas e não tem documentação nem garantia de estabilidade.

O app avisa que **não substitui** o alerta que chega no celular.

## 4. Localização

- O app pede só a localização **aproximada**, e apenas quando a pessoa toca em "Usar minha localização".
- As coordenadas são arredondadas para 2 casas (cerca de 1 km) antes de sair do aparelho. O servidor não as grava.
- Não há rastreamento: a posição é relida só com o app aberto e se a anterior tiver mais de 6 horas.
- Sem permissão, a pessoa escolhe o município numa lista (todos os do IBGE).
- O fuso vem da fonte do clima, então uma cidade escolhida à mão usa o horário dela.

## 5. Três tipos de informação, sempre rotulados

1. **Alerta da Defesa Civil** (IDAP) e **aviso meteorológico** (INMET): com órgão, severidade original, área, emissão, validade, descrição, recomendações, link e hora da verificação.
2. **Monitoramento de risco** (Cemaden): nível original (Moderado, Alto, Muito Alto).
3. **Atenção pela previsão**: calculada pelo app (chuva forte, calor, ar seco, vento). Não é aviso oficial.

O destaque na tela segue a gravidade da fonte:

| Destaque | INMET | Defesa Civil | Cemaden | O que muda |
|---|---|---|---|---|
| Forte | Grande Perigo | severa, extrema | Muito Alto | faixa no Início e no Pet; pet preocupado |
| Médio | Perigo | moderada | Alto | faixa no Início e no Pet; pet surpreso |
| Discreto | Perigo Potencial | baixa | Moderado | só um selo na linha do clima |

O INMET publica avisos para os próximos dias. Eles aparecem na tela (com "a partir de"), mas o pet só reage ao que vale agora ou começa em até 24 horas.

## 6. Atualização

- App: consulta ao abrir e ao puxar a tela, no máximo a cada 15 minutos. Nada em segundo plano.
- Servidor: clima a cada 10 min, previsão do INMET a cada 1 h, alertas a cada 5 a 10 min quando alguém consulta. O feed do IDAP é relido a cada 2 h por causa da janela de 12 h.
- Alertas ficam guardados até vencer, mesmo se a consulta seguinte falhar.
- Condição com mais de 1 hora não é mostrada como "agora" e não mexe no pet.
- Se uma fonte de avisos falhar, o app mantém os dela que ainda valem e não diz que "não há avisos".
- Quando o aviso lista os municípios, vale a lista. O desenho no mapa só é usado quando não há lista: um alerta de Contagem encostava na divisa e aparecia em Belo Horizonte.

## 7. Pet

Prioridade: segurança, horário, clima, rotina.

| Situação | Cenário | Roupa | Rosto |
|---|---|---|---|
| Chuva ou tempestade (dia ou noite) | chuvoso | pelo horário | curioso; surpreso na tempestade |
| Noite sem chuva | noite estrelada | pelo horário | pelo humor |
| Céu aberto | ensolarado | pelo horário | feliz, se o tempo estiver agradável; animado de manhã cedo e no fim da tarde |
| Parcialmente nublado | dia claro | pelo horário | pelo humor |
| Nublado ou neblina | nublado | pelo horário | pelo humor |
| Calor intenso | pelo céu | pelo horário | cansado |
| Sem dados | ensolarado de dia, noite à noite | pelo horário | pelo humor |

- **Roupa:** pijama das 22h às 6h (relógio do aparelho, o mesmo do humor do pet); uniforme no dia em que um exercício foi registrado; jardineira no resto.
- Quem escolhe uma cidade de outro fuso vê o céu daquela cidade, mas o pet dorme no horário de quem está com o celular.
- **Chuva à noite:** o cenário mostra a chuva (um céu estrelado mentiria) e o pet mostra a noite, de pijama e dormindo.
- **Testar roupas e expressões** continua valendo por cima de tudo, como prévia.

Critérios do app para o clima (não são classificações oficiais): calor com sensação de 39 °C ou mais, frio com 15 °C ou menos, ar seco com umidade até 30%, vento de 40 km/h ou rajadas de 60 km/h.

## 8. Limitações e custos

- **Uso comercial:** antes de publicar o app com anúncios, assinatura ou como produto, é preciso assinar a Open-Meteo (o endereço e a chave são configuráveis no servidor) ou trocar de provedor.
- Condições atuais são de modelo, com resolução de alguns quilômetros. Podem errar uma pancada localizada.
- INMET, Cemaden e IDAP não têm contrato nem documentação de API: podem mudar sem aviso. Quando uma fonte falha, o app diz qual.
- Sem notificação de alerta: o app só mostra quando está aberto.
- O servidor baixa a malha do IBGE (cerca de 4 MB) na primeira vez e o feed do IDAP (cerca de 12 MB) a cada leitura.
- No iPhone o projeto nunca foi compilado.

## 9. No código

| Onde | O quê |
|---|---|
| `healthy-backend/src/modules/weather/` | fontes, município, avisos guardados, `POST /weather/report` e `GET /weather/cities` |
| `lib/features/weather/` | dados, localização, cidade escolhida, linha do clima, faixa de alerta, folha de detalhes |
| `lib/features/weather/pet_context.dart` | regras de cenário, roupa, rosto e fala |
| `test/weather_test.dart`, `weather.spec.ts` | testes com dados **fictícios** |

Pacotes novos: `geolocator` (localização aproximada) e `url_launcher` (abrir a fonte) no app; `fast-xml-parser` (ler o CAP) no servidor.

Variáveis opcionais do servidor: `WEATHER_CACHE_DIR`, `WEATHER_OPENMETEO_URL`, `WEATHER_OPENMETEO_KEY`, `WEATHER_GEOCODING_URL`, `WEATHER_INMET_URL`, `WEATHER_IDAP_URL`, `WEATHER_CEMADEN_URL`, `WEATHER_IBGE_URL`.

## 10. Testes (16/12/2026)

- Automáticos: 379 no app e 19 do clima no servidor, todos passando, com dados fictícios.
- Emulador, fontes fictícias: sol, nublado, chuva com aviso, tempestade com alerta, calor, noite, parcialmente nublado, chuva à noite, fonte fora do ar e dado antigo (`art/capturas/clima/cenarios-ficticios.png` e `detalhes-ficticios.png`).
- Emulador, fontes reais: dez cidades consultadas com todas as fontes respondendo; captura de um alerta verdadeiro da Defesa Civil do Amazonas (`manaus-dados-reais.png`).
- Não testado: celular de verdade, iPhone, GPS real e um alerta chegando com o app aberto há horas.
- Alguns textos do IDAP chegam com caracteres trocados (`¿g/m³`) na própria fonte; o app mostra o texto oficial como veio.

