# Lindehavn

[Spill Lindehavn i nettleseren](https://hrafnir.github.io/lindehavn/). For å spille uten nett kan du laste ned `docs/index.html` og åpne filen lokalt. For å redigere spillet, importer **project.godot** i Godot 4.7.2 og trykk F5.

## Kom i gang

Fire nybyggere deler et midlertidig telt. De har med litt proviant og fyringsved. Tømmer og byggestein må de hente selv. Ledige nybyggere går ut fra leiren, hogger trær, plukker bær eller samler stein og bærer fangsten hjem. Velg **Auto** for å fordele arbeidet, eller klikk på en ressurs i kartet for å prioritere den.

Når **5 tømmer og 3 stein** er levert, kan du velge **Stuehus** og klikke på en ledig tomt. Det første huset kan reises med stokker og stein. Senere stuehus trenger også planker fra et sagbruk. Teltet fungerer som lager frem til både bolig og lagerhus er på plass.

Hvert stuehus rommer fire. Bygg et stuehus til for å få plass til nye innbyggere. Ved døgnskiftet kan én person flytte inn hvis byen har **minst 65 % trivsel** og en ledig seng i et ferdig stuehus. I landsbyoversikten ser du hvor mange senger som er ledige.

En **fiskerbu** ved elven gir jevn tilgang på mat. En **tømmerhogger** skaffer stokker til bygging og vedkløyving. Du velger selv når du vil utvide med brønn, sagbruk, åker og annen produksjon.

Familiene spiser og fyrer hver spilledag. Vedbehovet stiger om vinteren. Åpne **Husholdninger** for å bla mellom familiene og se hva de mangler. Under **Varelager** ser du varene som faktisk er levert. Klikk på et verksted for å se oppskrift, bemanning og arbeidsstatus.

| Produksjon | Forsyning |
| --- | --- |
| Tømmer | Tømmerhoggeren leverer stokker. Sagbruket lager planker. Vedkløyveren lager brensel. |
| Mat | Fiske og frukthager gir mat direkte. Møllen maler korn til mel for bakeriet. |
| Brygging | Bryggeriet bruker korn og ved. Vertshuset skjenker øl og øker trivselen i nærheten. |
| Stein og metall | Steinbruddet leverer byggestein. Malm går til smeltehytta og videre til smia. Ferdige verktøy øker utbyttet i gruva og steinbruddet. |
| Klær | Sauegården leverer ull. Skredderen syr klær som familiene henter på lageret. |

## Kontroller

| Handling | Kontroll |
| --- | --- |
| Flytt kameraet | Dra i kartet, WASD eller piltastene |
| Zoom og roter | Rullehjul og Q/E, eller knappene under kompasset |
| Gå til startutsnittet | Home eller klikk på kompasset |
| Pause | Mellomrom eller pauseknappen |
| Endre hastighet | Klikk på 1×, 2× eller 3× |
| Vis eller skjul byggemenyen | B |
| Avbryt plassering | Esc eller høyreklikk |
| Lagre eller starte på nytt | Hjelp-knappen øverst til høyre |

Byen lagres lokalt når du bygger, endrer driften eller passerer et døgnskifte. Fortsett i samme nettleser med filen på samme sted.

Har du en eldre landsby, kan du fortsette der du slapp. Velg **? → Ny landsby** for å erstatte den med en ny teltleir.

## Nettlesereksport

Prosjektet bruker Godots Compatibility-renderer. Med eksportmalene for Godot 4.7.2 installert kan du velge **Prosjekt → Eksporter → Web** og eksportere til `web/index.html` for vanlig webhotell. Den eksporten kan også pakkes som én lokal HTML-fil med Node.js.

```sh
node tools/build-web.mjs --pack web/index.pck --runtime web --output docs/index.html
```

GitHub Pages publiserer `docs/` fra `main`. En oppdatert `docs/index.html` publiserer neste spillversjon på samme adresse.

Spillet bruker Godot Engine og skriften Cormorant Garamond. Fontlisensen følger med i `art/OFL.txt`. [Godots lisens](https://godotengine.org/license/)
