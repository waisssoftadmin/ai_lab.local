# מסמך הדגמה: ai_lab.local

`ai_lab.local` היא תשתית מקומית למעבדת למידה ולהדגמה. המסמך מתאר איך משתמשים ביום-יום בכל המוצרים שהמעבדה מעלה על Mac אחד, ואיך להדגים כל שימוש. המעבדה מריצה את פלטפורמת NVIDIA Run:ai המלאה בגרסה `3.0.30`, את agentgateway `v1.8.1`, את kagent ו-Agent Substrate בגרסה `1.1.0`, ואת Prometheus, על אשכול Kubernetes מקומי בשם `runai-full` עם Kubernetes `v1.37.0`.

הגרסה האנגלית של המדריך: [demo-use-cases.en.md](demo-use-cases.en.md).

## כתובות ומסכים

אחרי ההתקנה, האפליקציה `ai_lab.local` מציגה את פרטי הכניסה וארבעה כפתורי פתיחה: Open Run:ai, Open agentgateway, Open kagent, Open Prometheus.

| מוצר | כתובת | למה פותחים אותו ביום-יום |
| --- | --- | --- |
| Run:ai | `https://runai.localhost` | מכסות, סביבות עבודה, אימון, תור |
| agentgateway API | `https://gateway.runai.localhost/v1/chat/completions` | קריאת מודל עם מפתח צוות |
| agentgateway UI | `https://agentgateway.runai.localhost/ui/` | מבט על השער, המסלול, המודל והמדיניות שרצים עכשיו |
| kagent | `https://kagent.runai.localhost` | סוכנים, harness, מודל, וכלי MCP |
| Prometheus | `https://prometheus.runai.localhost/graph` | יעדי ניטור, קיבולת GPU, ושאילתות |

| שדה Run:ai | ערך |
| --- | --- |
| Username | `admin@runai.localhost` |
| Password | `RunaiLocal1!` |

| מפתח agentgateway | ערך | מכסה לדקה |
| --- | --- | --- |
| Team A | `demo-team-a` | `100000` טוקנים |
| Team B | `demo-team-b` | `40` טוקנים |

הדפדפן עשוי להזהיר על התעודה המקומית בכל אחת מהכתובות. בהדגמה ממשיכים לאתר פעם אחת בכל כתובת.

## מה ההתקנה הזו כוללת

| רכיב | מה מותקן | שימוש יומי |
| --- | --- | --- |
| ממשק Run:ai | ממשק הניהול המלא, כולל Organization, Workload manager והגדרות | חלוקת GPU, שליחת עבודה, מעקב אחרי תור |
| אשכול | kind בשם `runai-full`, צומת אחד `runai-full-control-plane` | בסיס לכל המוצרים |
| GPU | 4 כרטיסים מדומים מסוג `NVIDIA-A10`, עם 24564 MiB לכל כרטיס | המתזמן רואה אותם ככרטיסים |
| תזמון | `kai-resource-management` ו-`karta` | הקצאה, המתנה, ושיתוף כרטיס |
| תור | `q-4500000`, שם תצוגה `default` | עבודה שממתינה למשאב |
| Node pool | `default` | ברירת המחדל ביצירת פרויקט |
| ניטור | Prometheus, בלי Grafana ובלי Alertmanager | בדיקת יעדים ושאילתות |
| כניסה | Keycloak מקומי, משתמש מנהל אחד | כניסה ל-Run:ai |
| agentgateway | Gateway `agentgateway-proxy`, מסלול `local-model`, מודל מדומה `httpbun`, שני מפתחות ושתי מדיניות | תעבורת מודל עם מפתח ומכסת טוקנים |
| kagent | לוח, harnesses, model config, ושני שרתי MCP | הגדרת סוכן וכליו |
| Agent Substrate | בריכת עובדים `kagent-default` וארגז חול `gvisor-default` | הרצת הסוכן בבידוד |

הכרטיסים המדומים מופיעים למתזמן כ-GPU. הם מאפשרים להדגים תור, מכסה, הקצאה ושיתוף כרטיס. הם לא מריצים חישוב CUDA על ה-Mac. אין ב-Mac הזה כרטיס NVIDIA פיזי.

בבדיקה החיה של ההתקנה הזו, לפני הדגמה, לא היו פרויקטים ולא היו workloads ב-Run:ai. ב-kagent לא היה סוכן מוגדר. ה-harnesses, ה-model config, שרתי ה-MCP ובריכת העובדים כן היו קיימים.

## מה חייבים לומר בתחילת כל הדגמה

משפט פתיחה מומלץ:

> זו התקנה מקומית על Mac אחד. Run:ai מתזמן GPU. agentgateway הוא הכניסה לקריאות מודל. kagent מגדיר סוכנים, ו-Agent Substrate מריץ אותם בארגז חול. Prometheus מראה שהרכיבים חיים. ארבעת כרטיסי ה-GPU מדומים, ומודל השער מדומה. שיחת סוכן חיה צריכה ספק מודל אמיתי.

אין להציג את ההדגמה כהוכחה לביצועי אימון, לזמן ריצה של מודל, לניצולת GPU אמיתית, או לשיחת סוכן שעונה בלי ספק מודל.

## מגבלות שקובעות מה אפשר להדגים

| נושא | מצב בהתקנה הזו | משמעות להדגמה |
| --- | --- | --- |
| GPU פיזי | אין | אין להריץ את תמונת האימון `kubeflow/pytorch-dist-mnist` כהוכחת אימון. התהליך מצפה ל-CUDA. |
| מספר צמתים | צומת אחד | אימון מבוזר על כמה צמתים לא ניתן להדגמה. |
| Inference של Run:ai | Knative לא הותקן | יצירת Inference והגשה של מודל אינן חלק מהדגמת Run:ai. קריאת המודל בהדגמה עוברת ב-agentgateway אל מודל מדומה. |
| NIM | לא הותקן | אין הדגמת NIM. |
| Grafana | כבוי | Prometheus זמין. Grafana לא. |
| מודל kagent | `default-model-config` הוא OpenAI `gpt-6.1-terra` | בלי `OPENAI_API_KEY` אמיתי בהתקנה, המפתח השמור הוא ערך מקומי שאינו מאפשר שיחה חיה. |
| מודל השער | `httpbun`, שם הבקשה `local-demo` | המודל המדומה מחזיר טקסט. הוא אינו ספק שקורא לכלים של סוכן. |
| ארגז חול | gVisor | ב-Mac הזה אין `/dev/kvm`, ולכן Agent Substrate משתמש ב-gVisor. |
| ממשק agentgateway | קריאה בלבד | הבקר דוחף את ההגדרה לשער. שינוי יומי נעשה במשאבי Kubernetes, ואז נקרא בממשק. |
| משאבי Mac | לפחות 8 CPUs ו-16 GiB | Mac חלש יותר נעצר במסך הבדיקה לפני ההתקנה. |
| רשת | נדרשת בהתקנה ובמשיכת תמונות | לפני הדגמה מושכים מראש את התמונות שבשימוש. |

## הכנה לפני הדגמה

1. לוודא שההתקנה הסתיימה, ושהאשכול במצב Connected.
2. לפתוח את `ai_lab.local` ולוודא שארבעת כפתורי הפתיחה עובדים.
3. לאשר את אזהרת התעודה פעם אחת בכל כתובת: Run:ai, agentgateway UI, השער, kagent, Prometheus.
4. להתחבר ל-Run:ai.
5. למשוך מראש את התמונות, כדי שההדגמה לא תמתין להורדה:

```bash
export KUBECONFIG="$HOME/.runai-local/full/kubeconfig"
docker pull jupyter/scipy-notebook
docker pull ubuntu:22.04
```

6. לסגור workloads שנשארו מהכנה קודמת.
7. להכין את הממשקים וטרמינל עם ה-kubeconfig למעלה.

בדיקה קצרה שכל המוצרים עונים:

```bash
export KUBECONFIG="$HOME/.runai-local/full/kubeconfig"
kubectl get nodes -o custom-columns='NAME:.metadata.name,GPU:.status.capacity.nvidia\.com/gpu'
curl -sk -o /dev/null -w 'runai %{http_code}\n' https://runai.localhost/
curl -sk -o /dev/null -w 'agentgateway ui %{http_code}\n' https://agentgateway.runai.localhost/ui/
curl -sk -o /dev/null -w 'kagent %{http_code}\n' https://kagent.runai.localhost/
curl -sk -o /dev/null -w 'prometheus %{http_code}\n' https://prometheus.runai.localhost/graph
```

התוצאה הצפויה ל-GPU היא `4`. Run:ai, ממשק agentgateway ו-kagent מחזירים `200`. Prometheus מחזיר `302` ומעביר לגרף.

בדיקת היום-יום של kagent ו-Agent Substrate:

```bash
kubectl -n kagent get harnesses,modelconfigs,remotemcpservers
kubectl get workerpools.ate.dev,sandboxconfigs.ate.dev -A
```

התוצאה הצפויה: harnesses בשמות `claude-default`, `codex-default`, `kagent-default`. model config בשם `default-model-config` עם ספק OpenAI ומודל `gpt-6.1-terra`. שני שרתי MCP, `kagent-api` ו-`kagent-tool-server`, במצב Accepted. בריכת העובדים `kagent-default` עם Ready `1`, וארגז החול `gvisor-default`.

## משאבים קבועים לתסריטי Run:ai

יוצרים פעם אחת, לפני הקהל או בתחילת ההדגמה. בהתקנה טרייה הרשימות האלה ריקות.

### מחלקה

1. Organization → Departments → New department
2. שם: `demo`
3. Cluster: `runai-full`
4. GPU quota של המחלקה: `4`

### שני פרויקטים

| פרויקט | מכסת GPU | מטרה |
| --- | --- | --- |
| `research` | `2` | סביבת עבודה, אימון מתוזמן, עצירה והמשך |
| `inference-team` | `1` | מכסה נפרדת, תור, ומניעת חריגה |

לכל פרויקט:

1. Organization → Projects → New project
2. Cluster: `runai-full`
3. Department: `demo`
4. Node pool: `default`
5. GPU quota לפי הטבלה
6. לתת למשתמש `admin@runai.localhost` גישה לפרויקט, אם המסך מבקש subject

### משאב מחשוב להדגמות

אם `one-gpu` לא מופיע בגלריה:

1. Workload manager → Compute resources, או יצירה חד-פעמית מתוך טופס ה-workload
2. שם: `one-gpu`
3. GPU devices per pod: `1`
4. CPU: `0.1`
5. Memory: `1Gi` לפחות, כי ברירת המחדל של 100 MB קטנה מדי לתמונות האלה על ה-Mac

ל-workspace של Jupyter עדיף `2Gi`.

## מי משתמש במה ביום-יום

| תפקיד | מוצר | פעולה יומית |
| --- | --- | --- |
| מנהל פלטפורמה | Run:ai | מכסה, פרויקט, ומדיניות |
| חוקר | Run:ai | פותח Jupyter, עוצר כשסיים, ומחזיר את ה-GPU |
| מפתח יישום | agentgateway | קורא למודל עם מפתח הצוות |
| מפעיל שער | agentgateway UI | בודק שהמסלול והמדיניות מחוברים, ואז משנה משאב Kubernetes כשצריך |
| בעל פלטפורמת סוכנים | kagent | בודק harness, מודל, וכלי MCP לפני שמגדיר סוכן |
| תשתית סוכנים | Agent Substrate | בודק שבריכת העובדים מוכנה ושהסוכן ירוץ ב-gVisor |
| תפעול | Prometheus | בודק יעדים, קיבולת GPU, ושהמתזמן והתור נאספים |

## סדר הדגמה מומלץ

| אורך | מה להראות |
| --- | --- |
| 15 דקות | בדיקת בוקר של כל הכתובות, כניסה ל-Run:ai, 4 GPUs, Jupyter |
| 30 דקות | כל ה-15 דקות, ואז מכסה, תור, וקריאת agentgateway בלי מפתח ועם מפתח |
| 60 דקות | כל ה-30 דקות, ואז שני צוותים, שיתוף GPU, ממשק agentgateway, לוח kagent, בריכת העובדים, ושאילתת Prometheus |
| יום עבודה | התסריט ב-use case 24: בוקר תפעול, עבודת חוקר, קריאת יישום, בדיקת סוכנים, וסגירה |

## use case 1: התקנה מקומית עד מסך הכניסה

מטרה: להראות שהמערכת עולה על Mac בלי אשכול קיים ובלי GPU פיזי.

משך: 2 דקות אם ההתקנה כבר הסתיימה. ההתקנה עצמה אורכת יותר, ולכן בהדגמה חיה עדיף להראות את המסכים ולא לחכות לכל ההתקנה.

תסריט:

1. לפתוח את `ai_lab.local`.
2. במסך הארכיטקטורה להראות את הסדר: Mac, Docker, containers, אשכול, ואז Run:ai עם agentgateway, kagent ו-Agent Substrate.
3. Continue. להראות Mac CPUs, Mac memory, disk, registries ו-ports.
4. אם ההתקנה כבר קיימת, להראות את מסך הבדיקה עם גרסאות הרכיבים. Start installation נשאר לא זמין כל עוד כל רכיב מותקן. אם שום רכיב לא מותקן, Delete everything אפור.
5. בסוף לפתוח את פרטי הכניסה, להראות את ארבעת כפתורי הפתיחה, ולהעתיק את הסיסמה.

מה הקהל צריך לראות: בדיקה לפני התקנה, התקנה עד הצלחה, וכתובות לכל המוצרים.

מה לא לעשות: לא להתחיל התקנה מלאה מול קהל, אלא אם יש זמן ואין צורך בתוצאה מיידית.

## use case 2: בדיקת בוקר של כל המוצרים

מטרה: להראות את תחילת יום העבודה. לפני שמישהו שולח עבודה או קורא למודל, בודקים שכל מסך עונה.

תסריט:

1. באפליקציה ללחוץ Open Run:ai, Open agentgateway, Open kagent, Open Prometheus.
2. ב-Run:ai להתחבר ולהראות שהאשכול `runai-full` במצב Connected.
3. בממשק agentgateway להראות שהדף נטען.
4. ב-kagent להראות שהלוח נטען.
5. ב-Prometheus להראות שהגרף נפתח.
6. בטרמינל להריץ את בדיקת הכתובות ואת בדיקת ה-GPU מסעיף ההכנה.

משפט לקהל: "זה סבב הבוקר. כל מוצר נפתח בכתובת שלו. אחר כך כל תפקיד ממשיך במסך שלו."

## use case 3: כניסה ומבט על האשכול

מטרה: להראות שהממשק המקומי מחובר לאשכול, ושיש 4 GPUs מדומים.

תסריט:

1. לפתוח `https://runai.localhost`.
2. להתחבר עם `admin@runai.localhost`.
3. לפתוח את מסך האשכול ולבחור `runai-full`.
4. להראות שהמצב Connected.
5. להראות את כמות ה-GPU, או את רשימת הצמתים אם המסך מציג אותה.
6. אם יש טרמינל פתוח, להריץ את פקודת `kubectl` מסעיף ההכנה ולהראות `4`.

משפט לקהל: "המספר 4 הוא מה שהמתזמן רואה. אלה כרטיסי `NVIDIA-A10` מדומים."

## use case 4: חלוקת משאבים בין צוותים

מטרה: להראות שמנהל מגדיר מחלקה, פרויקטים ומכסת GPU, ושכל פרויקט מקבל רק את החלק שלו.

תסריט:

1. ליצור את המחלקה `demo` עם מכסה 4, אם עוד לא נוצרה.
2. ליצור את `research` עם מכסה 2.
3. ליצור את `inference-team` עם מכסה 1.
4. בטבלת Projects להראות את שתי המכסות ואת העמודה Allocated GPUs על 0.
5. להסביר שסכום המכסות הוא 3, וכרטיס אחד נשאר מחוץ לשני הפרויקטים.

מה הקהל צריך לראות: אותה תשתית מחולקת לשני צוותים, עם מספר GPU שונה לכל צוות.

## use case 5: סביבת עבודה עם Jupyter

מטרה: להראות חוקר שנכנס לסביבת עבודה בדפדפן, בלי להתקין Python על המחשב שלו.

תסריט:

1. Workload manager → Workloads → +NEW WORKLOAD → Workspace.
2. Cluster: `runai-full`. Project: `research`.
3. Start from scratch. שם: `lab1`. CONTINUE.
4. Image URL: `jupyter/scipy-notebook`.
5. אם צריך כלי חיבור: +TOOL → Jupyter.
6. Command: `start-notebook.sh`.
7. Arguments: `--NotebookApp.token=''`.
8. Compute: 1 GPU, CPU `0.1`, memory `2Gi`.
9. CREATE WORKSPACE.
10. לחכות עד Running. זה עשוי לקחת כמה דקות במשיכה הראשונה של התמונה.
11. CONNECT → Jupyter.
12. במחברת להריץ:

```python
print("workspace is running")
```

13. לחזור לממשק ולהראות שה-workspace מחזיק GPU אחד בפרויקט `research`.

מה הקהל צריך לראות: סביבת עבודה חיה, וכניסה אליה מתוך Run:ai.

אם החיבור נכשל: לא להמשיך לנסות מול הקהל. להראות את מצב ה-workload, ולומר שהתמונה עדיין נמשכת או שה-Pod לא הגיע ל-Running.

## use case 6: עבודת אימון שמתוזמנת על GPU

מטרה: להראות workload מסוג Training שמבקש GPU, נכנס לתור, ומקבל כרטיס.

לא משתמשים כאן בתמונת האימון הרשמית של MNIST, כי היא דורשת CUDA. משתמשים בתמונה שנשארת רצה, כדי להדגים את התזמון.

תסריט:

1. +NEW WORKLOAD → Training.
2. Cluster: `runai-full`. Project: `research`.
3. Architecture: Standard. Start from scratch. שם: `train1`. CONTINUE.
4. Image URL: `ubuntu:22.04`.
5. Command: `sleep`.
6. Arguments: `3600`.
7. Compute: 1 GPU, CPU `0.1`, memory `1Gi`.
8. CREATE TRAINING.
9. להראות את המעבר Pending → Running.
10. בטבלת Projects להראות ש-`research` מחזיק עכשיו GPU אחד, או שניים אם `lab1` עדיין רץ.

משפט לקהל: "המתזמן הקצה כרטיס לעבודת האימון. העבודה עצמה כאן רק מחזיקה את הכרטיס, כי אין במחשב GPU פיזי שמריץ את האימון."

## use case 7: תור כשהמכסה נגמרת

מטרה: להראות שעבודה נוספת לא נעלמת. היא ממתינה עד שמתפנה GPU.

הכנה: `research` עם מכסה 2. `lab1` ו-`train1` רצים, ושניהם מחזיקים GPU.

תסריט:

1. ליצור Training נוסף בשם `train2`, באותו פרויקט, עם אותה תמונה ועם 1 GPU.
2. להראות ש-`train2` נשאר Pending.
3. לפתוח את פרטי ה-workload ולהראות שהוא ממתין למשאב.
4. לעצור את `train1`.
5. להראות ש-`train2` עובר ל-Running בלי שליחה מחדש.

מה הקהל צריך לראות: המכסה נאכפת, והעבודה הבאה נכנסת כשהמשאב משתחרר.

## use case 8: שני צוותים על אותם 4 כרטיסים

מטרה: להראות שפרויקט אחד לא לוקח את כל האשכול.

הכנה: `research` מחזיק 2 GPUs. `inference-team` ריק ומכסתו 1.

תסריט:

1. בפרויקט `inference-team` ליצור Training בשם `team-b1` עם 1 GPU, תמונה `ubuntu:22.04`, פקודה `sleep 3600`.
2. להראות ש-`team-b1` רץ, למרות ש-`research` כבר עובד.
3. ליצור ב-`inference-team` עבודה שנייה בשם `team-b2` עם 1 GPU.
4. להראות ש-`team-b2` ממתין, כי מכסת הפרויקט היא 1.
5. בטבלת Projects להראות את שתי השורות זו מול זו: מכסה, הקצאה, ועבודה ממתינה.

משפט לקהל: "הצוות השני קיבל את המכסה שלו. הוא לא נחסם על ידי הצוות הראשון, וגם לא יכול לעבור את המכסה שלו."

## use case 9: שיתוף כרטיס אחד בין שתי עבודות

מטרה: להראות GPU fraction. שתי עבודות יכולות לחלוק כרטיס אחד.

הכנה: לעצור את ה-workloads של `inference-team`, כדי שהמכסה 1 תהיה פנויה.

תסריט:

1. ב-`inference-team` ליצור Training בשם `share-a`.
2. Image: `ubuntu:22.04`. Command: `sleep`. Arguments: `3600`.
3. Compute: GPU devices `1`, ואז GPU fraction של 50% מזיכרון הכרטיס.
4. ליצור באותה דרך את `share-b`, גם הוא עם 50%.
5. להראות ששתי העבודות Running על אותו פרויקט, אף שהמכסה היא כרטיס אחד.
6. ליצור עבודה שלישית עם 50%. להראות שהיא ממתינה, כי הכרטיס כבר חולק במלואו.

אם מסך ה-fraction שונה בגרסה הזו: בטופס המשאב לבחור GPU devices `1`, להפעיל fraction, ולבקש 50% מזיכרון ההתקן.

## use case 10: עצירה והמשך של סביבת עבודה

מטרה: להראות שסביבת עבודה אפשר לעצור כדי לשחרר GPU, ולהחזיר אותה אחר כך.

תסריט:

1. לוודא ש-`lab1` במצב Running ומחזיק GPU.
2. לעצור את `lab1` מתוך תפריט הפעולות של ה-workload.
3. להראות שהמצב השתנה, ושה-GPU חזר לפרויקט.
4. אם יש עבודה שממתינה ב-`research`, להראות שהיא נכנסת לריצה.
5. להחזיר את `lab1` לריצה, ולהתחבר שוב ל-Jupyter.

מה הקהל צריך לראות: המשאב לא נשאר תפוס כשהחוקר לא עובד.

## use case 11: עבודה שמבקשת יותר ממה שיש

מטרה: להראות שהמתזמן לא מפעיל עבודה שאין לה מספיק כרטיסים.

תסריט:

1. בפרויקט `research` ליצור Training בשם `too-big` עם 4 GPUs.
2. להראות שהעבודה לא רצה, כי מכסת הפרויקט היא 2.
3. למחוק או לעצור את `too-big` בסוף ההדגמה, כדי שלא יישאר בתור.

משפט לקהל: "הבקשה נשארת גלויה כממתינה. היא לא לוקחת כרטיסים מפרויקט אחר."

## use case 12: מבט תפעולי על העבודות

מטרה: להראות שמנהל רואה מי מחזיק משאב, בלי להיכנס לכל Pod.

תסריט:

1. לפתוח Workload manager → Workloads.
2. לסנן לפי פרויקט `research`, ואחר כך לפי `inference-team`.
3. להראות סוג עבודה, מצב, ומספר GPUs.
4. לפתוח עבודה אחת ולהראות את פרטי ההקצאה.
5. לחזור לטבלת Projects ולהראות Allocated GPUs מול GPU quota.

אם עמודת ניצולת GPU מציגה 0 או ערך ריק: לומר שזה צפוי, כי הכרטיסים מדומים ואין חישוב GPU אמיתי למדוד.

## use case 13: משתמש נוסף והרשאה לפרויקט אחד

מטרה: להראות שמנהל יכול ליצור משתמש ולתת לו גישה רק לצוות שלו.

תסריט:

1. ליצור משתמש מקומי, אם מסך המשתמשים מאפשר יצירה בלי ספק זהויות חיצוני.
2. לתת לו תפקיד על הפרויקט `research` בלבד.
3. להתנתק ולהתחבר כמשתמש הזה.
4. להראות שהוא רואה את `research` ולא שולח עבודה ל-`inference-team`.
5. לחזור למשתמש המנהל.

אם יצירת משתמש מקומי לא זמינה במסך: לא לאלתר מול הקהל. להראות את רשימת ה-subjects על הפרויקט, ולהסביר שהגישה נקבעת שם.

## use case 14: מדיניות על פרויקט

מטרה: להראות שמנהל יכול לחייב ערך, למשל זמן ריצה או כמות GPU, במקום לסמוך על מי שמגיש את העבודה.

תסריט קצר, רק אם מסך המדיניות מופיע בהתקנה הזו:

1. לפתוח את מדיניות ברירת המחדל של workspace או training.
2. להגדיר כלל שמונע בקשה של יותר מ-GPU אחד בפרויקט `research`.
3. לנסות ליצור workload עם 2 GPUs.
4. להראות שהשליחה נחסמת או שהערך נכפה, לפי מה שהמסך מציג.

אם מסך המדיניות לא מופיע: לדלג. לא להציג את זה כתקלה של ההדגמה.

## use case 15: יישום קורא למודל עם מפתח צוות

מטרה: להראות את השימוש היומי של מפתח יישום. הקוד לא פונה למודל ישירות. הוא שולח בקשה ל-agentgateway עם מפתח הצוות.

השער שולח את הבקשה למודל מדומה מקומי. שם המודל בבקשה הוא `local-demo`.

תסריט:

1. באפליקציה להראות את כתובת ה-API ואת מפתח Team A.
2. להריץ:

```bash
curl -sk https://gateway.runai.localhost/v1/chat/completions \
  -H 'Authorization: Bearer demo-team-a' \
  -H 'Content-Type: application/json' \
  -d '{"model":"local-demo","messages":[{"role":"user","content":"demo"}],"httpbun":{"content":"agentgateway demo response with enough tokens to count"}}'
```

3. להראות סטטוס 200, ושהתשובה כוללת `agentgateway demo response`.

משפט לקהל: "ביום-יום היישום מחזיק מפתח צוות. השער בודק את המפתח, ואז מעביר את הבקשה למודל."

## use case 16: קריאה בלי מפתח נעצרת

מטרה: להראות שהשער דורש מפתח לפני שהוא מעביר בקשה למודל.

תסריט:

1. להריץ את אותה כתובת בלי כותרת Authorization:

```bash
curl -sk -o /dev/null -w '%{http_code}\n' https://gateway.runai.localhost/v1/chat/completions \
  -H 'Content-Type: application/json' \
  -d '{"model":"local-demo","messages":[{"role":"user","content":"demo"}]}'
```

2. להראות שהסטטוס הוא 401.
3. באפליקציה אפשר גם ללחוץ Run gateway demo. היא בודקת 401 בלי מפתח, 200 לצוות A, ו-429 לצוות B.

מה הקהל צריך לראות: בלי מפתח הבקשה נעצרת בשער.

## use case 17: צוות שמגיע למכסת הטוקנים

מטרה: להראות שמכסת טוקנים נאכפת על הצוות, גם כשהמפתח תקין.

לצוות B יש 40 טוקנים לדקה. התשובה הארוכה של ההדגמה ממלאת את המכסה מהר.

תסריט:

1. לחזור על קריאת use case 15 עם `demo-team-b` במקום `demo-team-a`.
2. להראות שהקריאה הראשונה יכולה להצליח.
3. לחזור על הקריאה עד שהסטטוס הופך ל-429.
4. להסביר שהמכסה מתאפסת אחרי דקה.

אם הדגמת השער כבר רצה באותה דקה, צוות B עלול לקבל 429 כבר בקריאה הראשונה. ממתינים דקה ומריצים שוב.

משפט לקהל: "לכל צוות יכולה להיות מכסה משלו. צוות A ממשיך לעבוד בזמן שצוות B נעצר."

## use case 18: מפעיל השער קורא את ההגדרה החיה

מטרה: להראות את מסך היום-יום של מי שמתפעל את agentgateway. הממשק מציג את מה שהשער קיבל. הוא לקריאה בלבד, כי הבקר דוחף את ההגדרה ממשאבי Kubernetes.

תסריט:

1. לפתוח `https://agentgateway.runai.localhost/ui/`, או ללחוץ Open agentgateway.
2. להראות שהממשק נטען, ושהוא מציג את ההגדרה הפעילה של השער.
3. בטרמינל להראות את אותם משאבים:

```bash
export KUBECONFIG="$HOME/.runai-local/full/kubeconfig"
kubectl -n agentgateway-system get gateway,httproute,agentgatewaybackend,agentgatewaypolicy
```

4. להראות:
   - Gateway `agentgateway-proxy` במצב PROGRAMMED
   - HTTPRoute `local-model`
   - Backend `local-model` במצב Accepted
   - Policy `demo-keys` ו-Policy `demo-token-budget`, שתיהן Accepted ו-Attached
5. להראות את המכסות במדיניות:

```bash
kubectl -n agentgateway-system get agentgatewaypolicy demo-token-budget -o jsonpath='{.spec.traffic.rateLimit}{"\n"}'
```

6. לומר ששינוי יומי, למשל מכסה אחרת, נעשה במשאב `AgentgatewayPolicy`. אחרי שהבקר מעדכן את השער, הממשק מראה את הערך החדש.

מה הקהל צריך לראות: הממשק וה-kubectl מתארים את אותו שער. הממשק הוא חלון למצב החי.

אם הממשק לא נטען: לבדוק שהכתובת מסתיימת ב-`/ui/`. הנתיב `/config_dump` לא פורסם החוצה, והוא מחזיר 404.

## use case 19: פתיחת יום בפלטפורמת הסוכנים

מטרה: להראות מה בעל פלטפורמת הסוכנים בודק לפני שהוא מגדיר סוכן.

תסריט:

1. לפתוח `https://kagent.runai.localhost`, או ללחוץ Open kagent.
2. להראות שהלוח נטען.
3. בלוח, אם המסכים מופיעים, לפתוח את רשימת ה-harness, את הגדרת המודל, ואת שרתי ה-MCP.
4. בטרמינל להראות את אותם אובייקטים:

```bash
export KUBECONFIG="$HOME/.runai-local/full/kubeconfig"
kubectl -n kagent get harnesses,modelconfigs,remotemcpservers
```

5. להראות שלושה harnesses: `kagent-default`, `claude-default`, `codex-default`.
6. להראות ש-`default-model-config` מצביע ל-OpenAI ולמודל `gpt-6.1-terra`.
7. להראות ששני שרתי MCP, `kagent-api` ו-`kagent-tool-server`, במצב Accepted.
8. לומר שבהתקנה הזו עדיין אין סוכן מוגדר. היום-יום מתחיל מהמשאבים האלה, ואחר כך יוצרים סוכן שמשתמש בהם.

מה הקהל צריך לראות: kagent כבר מכיל את סביבת העבודה של הסוכן: איך הוא רץ, לאיזה מודל הוא פונה, ואילו כלים זמינים לו.

## use case 20: מה צריך כדי שסוכן יענה

מטרה: להראות את הגבול של השיחה החיה, בלי להציג לוח ריק כתקלה.

תסריט:

1. להשאיר את לוח kagent פתוח.
2. לומר ששיחה חיה צריכה ספק מודל שיודע לקרוא לכלים.
3. להראות שהמודל המדומה של agentgateway מחזיר טקסט קבוע, ולכן הוא לא ממלא את התפקיד הזה.
4. אם ההתקנה נעשתה בלי `OPENAI_API_KEY`, לומר שהמפתח השמור הוא ערך מקומי, ושהשיחה לא תענה.
5. אם לפני ההתקנה הוגדר `OPENAI_API_KEY` אמיתי, אפשר לנסות שיחה אחת. אם היא לא עונה, עוצרים ומראים את model config ואת מצב ה-harness.

משפט לקהל: "ההתקנה מכינה את kagent ואת הכלים. התשובה של הסוכן תלויה בספק המודל."

## use case 21: Agent Substrate מריץ את הסוכן בארגז חול

מטרה: להראות את שכבת ההרצה. kagent מגדיר את הסוכן. Agent Substrate מחזיק בריכת עובדים ומריץ כל סוכן בארגז חול.

תסריט:

1. להריץ:

```bash
export KUBECONFIG="$HOME/.runai-local/full/kubeconfig"
kubectl get sandboxconfigs.ate.dev
kubectl -n kagent get workerpools.ate.dev
kubectl -n ate-system get pods
kubectl -n kagent get pods
```

2. להראות sandbox בשם `gvisor-default`.
3. להראות worker pool בשם `kagent-default`, עם Desired `1` ו-Ready `1`, ושה-sandbox שלו הוא `gvisor-default`.
4. ב-`ate-system` להראות שה-pods של הבקרה רצים: `ate-api-server`, `ate-controller`, `atelet`.
5. ב-`kagent` להראות ש-`kagent-controller`, `kagent-ui`, ו-pod של בריכת העובדים רצים.
6. לומר שב-Mac הזה אין `/dev/kvm`, ולכן הארגז הוא gVisor.

אם `kubectl ate` זמין אחרי ההתקנה, אפשר להוסיף:

```bash
export PATH="$HOME/.runai-local/full/bin:$PATH"
kubectl ate --help
```

הפקודה הזו רק מראה שהכלי של Agent Substrate מותקן. את מצב הבריכה מראים ב-`kubectl get`.

משפט לקהל: "ביום-יום בודקים שהבריכה מוכנה. כשסוכן רץ, הוא רץ בעובד של הבריכה, בתוך ארגז החול."

## use case 22: Prometheus בתחילת המשמרת

מטרה: להראות איך תפעול בודק שהניטור אוסף את הרכיבים.

תסריט:

1. לפתוח `https://prometheus.runai.localhost/graph`, או ללחוץ Open Prometheus.
2. לפתוח את דף Targets.
3. להראות שהיעדים של Run:ai במצב up: `runai-scheduler-default`, `queue-controller`, `project-controller`, `nodepool-controller`, `runai-agent`.
4. להראות ש-`nvidia-dcgm-exporter`, `kubelet`, ו-`kube-state-metrics` במצב up.
5. אם `kube-scheduler`, `kube-controller-manager`, `kube-etcd`, או `kube-proxy` מופיעים down: לומר שבאשכול kind המקומי היעדים האלה לא נפתחים לאיסוף. שאר היעדים של הפלטפורמה הם הבדיקה של היום-יום.

בבדיקה החיה היו 28 יעדים פעילים, ו-24 מהם היו up.

אפשר להראות את אותו מספר מה-API:

```bash
curl -sk https://prometheus.runai.localhost/api/v1/targets \
  | python3 -c 'import json,sys; ts=json.load(sys.stdin)["data"]["activeTargets"]; print(len(ts), "targets", sum(t["health"]=="up" for t in ts), "up")'
```

## use case 23: שאילתת GPU ב-Prometheus

מטרה: להראות שתפעול יכול לשאול את Prometheus על הקיבולת שהמתזמן רואה, ועל סדרות ה-GPU שהאקספורטר מדווח.

תסריט:

1. בתיבת השאילתה להריץ:

```promql
kube_node_status_capacity{resource="nvidia_com_gpu"}
```

2. להראות שהערך הוא 4, על הצומת `runai-full-control-plane`.
3. להריץ:

```promql
DCGM_FI_DEV_GPU_UTIL
```

4. להראות 4 סדרות, עם `modelName="NVIDIA-A10"`.
5. לומר שהסדרות מוכיחות שהאקספורטר מדווח. הן לא מוכיחות ניצולת של חישוב אמיתי, כי הכרטיסים מדומים.

אחרי use case 6 אפשר לחזור ל-Prometheus ולהראות שהיעדים של המתזמן והתור עדיין up בזמן שהעבודה רצה. זו בדיקת תפעול, לא מדידת ביצועים.

## use case 24: יום עבודה שעובר בין המוצרים

מטרה: להראות את הזרימה היומית על אותה התקנה, בלי לקפוץ בין מוצרים בלי הקשר.

משך: כ-20 דקות, אחרי שהמשאבים של Run:ai כבר קיימים.

תסריט:

1. בוקר: use case 2, ואז use case 22. כל המסכים עונים, ויעדי Run:ai ב-Prometheus במצב up.
2. מנהל: use case 4, אם הפרויקטים עוד לא קיימים.
3. חוקר: use case 5. Jupyter רץ, ופרויקט `research` מחזיק GPU אחד.
4. תפעול: use case 12, ואז use case 23. רואים מי מחזיק GPU, ו-Prometheus עדיין מדווח 4 כרטיסים.
5. מפתח יישום: use case 16 ואז use case 15. בלי מפתח 401, עם מפתח צוות A התשובה חוזרת.
6. מפעיל שער: use case 18. המדיניות שחסמה את הקריאה בלי מפתח מופיעה בממשק וב-kubectl.
7. בעל פלטפורמת סוכנים: use case 19 ואז use case 21. ה-harness, המודל, הכלים ובריכת העובדים מוכנים.
8. סוגרים עם use case 20: שיחה חיה ממתינה לספק מודל.

משפט לקהל: "זה אותו Mac ואותו אשכול. Run:ai מחלק GPU. agentgateway מקבל את קריאות המודל. kagent ו-Agent Substrate מכינים את הרצת הסוכן. Prometheus מראה שהחלקים האלה חיים."

## use case 25: מחיקה וחזרה למחשב נקי

מטרה: להראות שאפשר להסיר את ההתקנה המקומית.

תסריט:

1. באפליקציה ללחוץ Delete everything, ואז לאשר Delete everything בחלון.
2. להראות שהפעולה מסירה את Run:ai, את agentgateway, את kagent, את Agent Substrate, את Docker, ואת kind, kubectl ו-Helm.
3. Homebrew נשאר על המחשב.
4. אחרי המחיקה, Check again. אם שום רכיב לא מותקן, Delete everything חוזר להיות אפור.

לא להריץ את זה באמצע הדגמה. זה סוגר את כל הכתובות המקומיות.

## מה לא להדגים בהתקנה הזו

| הדגמה | למה לא |
| --- | --- |
| אימון MNIST או PyTorch על GPU | התמונה הרשמית דורשת CUDA, והכרטיסים מדומים |
| מדידת זמן אימון או ניצולת GPU | אין חומרת GPU אמיתית למדוד |
| Distributed training על כמה צמתים | באשכול יש צומת אחד |
| Inference עם Triton או Knative | Knative לא הותקן, ו-Triton מצפה ל-CUDA |
| NIM | הרכיב לא הותקן |
| Grafana | כבוי בהתקנה המקומית |
| עריכת agentgateway מתוך הממשק | הממשק מציג את ההגדרה שהבקר דחף. השינוי נעשה במשאבי Kubernetes |
| שיחת kagent בלי ספק מודל | המודל המדומה של השער לא קורא לכלים, והמפתח המקומי אינו מפתח OpenAI |
| אשכול עם כמה Macs | ההתקנה בונה אשכול מקומי אחד |

## סגירת הדגמה

1. לעצור או למחוק את כל ה-workloads שנוצרו.
2. להשאיר את הפרויקטים אם תהיה הדגמה נוספת באותו יום.
3. לומר שוב מה היה אמיתי ומה היה מדומה: הממשקים, המכסות, התזמון, מפתחות השער, והגדרות kagent ו-Agent Substrate אמיתיים. כרטיסי ה-GPU ומודל השער מדומים. תשובת סוכן חיה תלויה בספק מודל.

## תקלות נפוצות בזמן הדגמה

| מה רואים | מה לעשות |
| --- | --- |
| הדפדפן מזהיר על התעודה | להמשיך לאתר. התעודה נוצרה על ה-Mac הזה. לאשר אותה בכל כתובת בנפרד. |
| Workspace נשאר Pending | לבדוק שהפרויקט קיבל מכסת GPU, ושיש כרטיס פנוי. |
| התמונה נמשכת זמן רב | לחכות. במשיכה הראשונה זה תקין. לכן מושכים תמונות לפני ההדגמה. |
| Jupyter לא נפתח | לבדוק שה-workspace במצב Running, ואז CONNECT. |
| עבודה עם 1 GPU לא רצה בפרויקט חדש | הפרויקט נוצר בלי מכסה, או בלי גישה למשתמש. |
| ממשק agentgateway לא נפתח | לפתוח את הכתובת עם `/ui/` בסוף. |
| צוות B מקבל 429 מיד | המכסה של הדקה כבר נוצלה. להמתין דקה. |
| לוח kagent נפתח ואין תשובת סוכן | לבדוק את model config. בלי ספק מודל אמיתי זו המגבלה של ההתקנה. |
| Prometheus מראה כמה יעדי control plane במצב down | באשכול kind זה צפוי. לבדוק שהיעדים של Run:ai, kubelet ו-DCGM במצב up. |
| הממשק לא עולה | לפתוח את `ai_lab.local` ולבדוק שההתקנה הסתיימה. |
| `kubectl` לא מוצא אשכול | להגדיר `KUBECONFIG` ל-`$HOME/.runai-local/full/kubeconfig`. אחרי Delete everything הקובץ כבר לא קיים. |
