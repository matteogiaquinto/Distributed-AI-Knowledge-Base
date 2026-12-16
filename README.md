# Distributed AI Knowledge Base

**Systèmes concurrents et distribués – Final Project**  
Faculty of Economics and Business, University of Neuchâtel  
Prof. Pascal Felber  
Bachelor of Science in Data Science

**Authors and student numbers**

- Imhof Ethan / 24-505-489
- Giaquinto Matteo / 24-506-081

[Read the report as a PDF](Distributed_AI_Knowledge_Base.pdf)

## Table of Contents

- [Executive Summary](#executive-summary)
- [1. Introduction](#1-introduction)
- [2. State of the Art](#2-state-of-the-art)
- [3. Presentation of the Solution](#3-presentation-of-the-solution)
  - [3.1. General Architecture](#31-general-architecture)
  - [3.2. The Web Interface](#32-the-web-interface)
  - [3.3. Distribution and Replication](#33-distribution-and-replication)
  - [3.4. Distributed Search](#34-distributed-search)
  - [3.5. Versions and Synchronisation](#35-versions-and-synchronisation)
- [4. Validation and Results](#4-validation-and-results)
  - [4.1. Availability of the Documents](#41-availability-of-the-documents)
  - [4.2. Sequential and Concurrent Searches](#42-sequential-and-concurrent-searches)
  - [4.3. Retrieval and Quality of the Answers](#43-retrieval-and-quality-of-the-answers)
- [5. Discussion](#5-discussion)
- [6. Bibliography](#6-bibliography)
- [A. Appendix – Deployment and Use](#a-appendix--deployment-and-use)
- [B. Appendix – The Caveman Experiment](#b-appendix--the-caveman-experiment)

## List of Figures and Graphs

- Figure 1 – A question addressed to node B
- Figure 2 – The document collection and upload button
- Figure 3 – A question, its answer and the associated passages
- Table 1 – Copies per node and versions accessible from B
- Table 2 – Search time and throughput with three active nodes
- Figure 4 – Questions for which all the required documents were retrieved
- Table 3 – Retrieval and manual assessment of the answers using Qwen
- Table B1 – Storage, retrieval and answers before and after rewriting the documents

## Executive Summary

This project addresses a practical question: how can an assistant answer questions using documents that are stored on several servers? We developed a distributed knowledge base that combines document replication, concurrent search and an artificial intelligence model. We evaluated the availability of the documents and the quality of the resulting answers.

Our design draws on consistent hashing, which assigns data to positions on a ring, and on Retrieval-Augmented Generation (RAG), which supplies a language model with relevant passages. The application brings these ideas together in a web interface. Users can add text documents, ask questions and consult the sources selected for an answer.

The system stores each document and its index on two nodes. In our experiment with 24 documents, all remained accessible after two nodes were stopped in succession, provided the first failure had been repaired. With three nodes, searching them simultaneously reduced the median retrieval time from 100.6 to 88.4 milliseconds for one question at a time. These measurements exclude answer generation.

We also evaluated answers to 29 questions about a fictitious company. The expected documents were retrieved for all 25 questions that could be answered from the corpus, but only 20 of those answers met all our criteria. Four additional questions tested whether the assistant acknowledged missing information, which it did in one case. These results show the importance of checking the content of the passages and the answer, even when the expected documents have been retrieved.

## 1. Introduction

“How many days a week can I work from home?” We used this question to introduce our project during the oral presentation. In the fictitious company used for our tests, the answer is given in a single document. An employee can work from home up to two days a week, with their supervisor’s agreement. On Tuesdays, the whole team works at the office in Fribourg.

Let us now consider a second question. Does the offer chosen by a client cover its three sites? The project description specifies the number of sites and the offer chosen, whereas a second document gives the limit of five sites. In order to justify the answer, we therefore need information from two different documents.

The objective of our project was to develop an assistant capable of retrieving this information, even when the documents are stored on different servers. More specifically, we sought to answer the following questions.

- Which documents can we still retrieve when a server becomes unavailable? What if a second server stops shortly afterwards?

- How does the time required for a search vary when we query the servers simultaneously and when several users submit a question at the same time?

- To what extent does finding the expected documents allow us to answer the question correctly?

## 2. State of the Art

With a centralised index, each question can be addressed to a single server. However, if this server becomes unavailable, a copy of the text on another machine is of little use for a vector search. We therefore chose to store the index and the text together.

To distribute these data, we used the principle of consistent hashing presented in the course. In Chord, a key is assigned to its successor on a ring, and each peer can locate this successor using a routing table. With only three members, each of our servers can calculate the entire ring locally.

Dynamo extends this principle by assigning a key to several distinct machines and allows a substitute to accept a write when a preferred machine is unavailable. In our case, the two designated servers must both acknowledge a new version. We thus accept that some writes will fail during an interruption, even if two servers are still running.

Following the principle of Retrieval-Augmented Generation (RAG), we provide the model with the passages retrieved for each question. A change in company policy then requires updating the documents without retraining the model.

## 3. Presentation of the Solution

### 3.1. General Architecture

We developed a web application. The user can upload a text file, ask a question and consult the passages used to answer it. Our three Elixir nodes run in separate Docker containers on one computer. Each serves the same React interface using Plug and Cowboy.

![A question addressed to node B](figures/architecture.png)

*Figure 1 – A question addressed to node B*

In Figure 1, B coordinates the search because it received the question. It consults its own data and those of A and C by means of remote procedure calls (RPCs). Any node can act as coordinator. All three use the same instance of Ollama to calculate vectors and generate answers.

### 3.2. The Web Interface

The *Documents* page lists the files available through the connected nodes and allows users to add a text file. In the conversation page, users enter a question and can open the passages associated with the answer. The captures below show the interface with the document list and a saved answer from our experiment replayed for illustration.

![The document collection and upload button](figures/documents.png)

*Figure 2 – The document collection and upload button*

![A question, its answer and the associated passages](figures/conversation.png)

*Figure 3 – A question, its answer and the associated passages*

### 3.3. Distribution and Replication

When a document is added, we divide it into passages and use Ollama to calculate a numerical vector, called an *embedding*, for each one. The text, passages and vectors are stored together. Consistent hashing assigns each version to two distinct nodes on a ring. Each node holds its data in a disk-based DETS table.

Both designated nodes must confirm an insertion. If a confirmation is missing, the application reports an error and provides an identifier for repair. A supervisor can restart the storage process independently of the web server.

### 3.4. Distributed Search

The node receiving a question acts as coordinator. It calculates a vector for the question and searches the connected nodes simultaneously. Each node compares that vector with the vectors of its passages using cosine similarity. The coordinator combines the results, removes duplicate copies and selects the five highest-scoring passages. Ollama then uses these passages to generate an answer. The user is warned if a node is unavailable.

### 3.5. Versions and Synchronisation

Only the node of origin can create a new version of a document. When a newer version is visible, its parent is excluded from search results. Uploading a file twice creates two independent documents.

Nodes compare their inventories when membership changes and periodically afterwards. Missing copies are restored without overwriting divergent versions. With two nodes, each receives the versions it lacks. When a third node returns, the original placements are restored and additional copies are retained. As nodes make decisions from the replies available to them, a network interruption can hide a more recent version.

## 4. Validation and Results

We evaluated the system using 24 French documents from a fictitious company, divided into 72 passages, and 29 questions with an answer key. All 22 automated tests passed. The following experiments used three containers on one computer.

### 4.1. Availability of the Documents

Each version was initially stored on two nodes. After stopping A, we waited until B and C had repaired the missing copies before stopping C. Table 1 shows that B could then access all 24 versions. Without this prior repair, B alone could access only 13.

| **Stage of the experiment**    | **A** | **B** | **C** | **Versions accessible** |
|:-------------------------------|:-----:|:-----:|:-----:|:-----------------------:|
| Initial distribution           |  15   |  13   |  20   |          24/24          |
| After stopping A and repairing |   –   |  24   |  24   |          24/24          |
| After stopping C as well       |   –   |  24   |   –   |          24/24          |
| B alone, without prior repair  |   –   |  13   |   –   |          13/24          |

*Table 1 – Copies per node and versions accessible from B*

After the nodes restarted, the additional copies were retained. We also checked that a missing node caused a warning and that a write requiring an unavailable node returned an error.

### 4.2. Sequential and Concurrent Searches

We compared searches in which the coordinator waited for each node in turn with searches sent to all available nodes at once. For this measurement, passage and question vectors were calculated in advance using character trigrams. The times therefore measure retrieval and exclude answer generation. Each result in Table 2 summarises 522 searches over three deployments.

| **Measure with three nodes** | **Questions at a time** | **Sequential** | **Concurrent** |
|:-----------------------------|:-----------------------:|---------------:|---------------:|
| Median search time           |            1            |       100.6 ms |        88.4 ms |
| Median search time           |            4            |       320.8 ms |       284.3 ms |
| Searches per second          |            4            |            9.5 |           11.1 |

*Table 2 – Search time and throughput with three active nodes*

Searching concurrently reduced the median for one question by approximately 12%. With four questions at a time, the median was lower in two of the three deployments. All 6,264 searches produced the same five passages in the same order as an independent calculation.

### 4.3. Retrieval and Quality of the Answers

We also tested the 29 questions with *qwen3-embedding:0.6b* for the search and *qwen3.5:2b* for the answers. For 25 questions, the answer key identified the necessary documents. The other four were deliberately designed to ask for information absent from the corpus, in order to check whether the assistant would acknowledge this limitation.

For each of the first 25 questions, we verified whether all the expected documents appeared among the first $k$ passages. Figure 4 compares the results recorded with the original documents and those obtained with the character counts used in the preceding section.

![Questions for which all the required documents were retrieved](figures/coverage.png)

*Figure 4 – Questions for which all the required documents were retrieved*

With only two passages, we obtained all the expected titles for 24 questions out of 25 with Qwen and for 14 with the trigrams. With five passages, these figures increased to 25 and 19 respectively. However, does the presence of the title suffice to answer the question?

| **Information required** | **Questions** | **All titles found** | **Answers accepted** |
|:-------------------------|:-------------:|:--------------------:|:--------------------:|
| One document             |      20       |          20          |          18          |
| Two documents            |       5       |          5           |          2           |
| Information unavailable  |       4       |          –           |          1           |
| **Total**                |    **29**     |      **25/25**       |      **21/29**       |

*Table 3 – Retrieval and manual assessment of the answers using Qwen*

One reviewer, aware of the method used, defined the scoring rule after collection. We accepted an answer if it included all the elements of the answer key without any material error. When the information was missing, the assistant also had to say so explicitly.

As shown in Table 3, we accepted 18 answers out of 20 for a single document, but only two out of five when two documents were required. In Appendix B, we examine the effect of shortening the documents before indexing them.

## 5. Discussion

Let us return to the question about a client’s three sites. The first passage mentioned the selected offer and the three sites. The fourth contained only the title, status and revision date of the offer. The assistant answered “yes” without mentioning the limit of five sites. When we excluded headings without replacing them, the number of questions with all the required documents fell from 25 to 24.

The interpretation of the 21 accepted answers also depends on our criteria. When asked which columns were necessary to import meter readings, the assistant gave all four names correctly. We rejected the answer because it omitted the CSV format and UTF-8 encoding, both present in the passage. Similarly, the assistant indicated that the monthly price was unavailable but omitted the reference to the signed offer. In both cases our answer key went beyond the question.

Only five questions required two documents. It would be interesting to repeat the experiment with more such questions, comparing the present division into passages with one in which each paragraph is preceded by the title of the document.

The second interruption left all 24 documents accessible after repair, but with only one copy available. Furthermore, all three nodes shared one computer and depended on Ollama for new questions. For a larger collection, we would first compare identifiers and hashes. Two nodes with identical contents could then avoid exchanging all their vectors.

## 6. Bibliography

DeCandia, G., Hastorun, D., Jampani, M., Kakulapati, G., Lakshman, A., Pilchin, A., Sivasubramanian, S., Vosshall, P., & Vogels, W. (2007). Dynamo: Amazon’s highly available key-value store. *Proceedings of SOSP*, 205–220. [doi:10.1145/1294261.1294281](https://doi.org/10.1145/1294261.1294281)

Felber, P. (2026–2027). *Decentralised lookup and storage: DHTs* \[Lecture slides\]. Concurrent and Distributed Computing, IN.5022. University of Neuchâtel.

Lewis, P., Perez, E., Piktus, A., Petroni, F., Karpukhin, V., Goyal, N., Küttler, H., Lewis, M., Yih, W., Rocktäschel, T., Riedel, S., & Kiela, D. (2020). Retrieval-augmented generation for knowledge-intensive NLP tasks. *Advances in Neural Information Processing Systems, 33*, 9459–9474. [arXiv:2005.11401](https://arxiv.org/abs/2005.11401)

Stoica, I., Morris, R., Karger, D., Kaashoek, M. F., & Balakrishnan, H. (2001). Chord: A scalable peer-to-peer lookup service for Internet applications. *Proceedings of ACM SIGCOMM*, 149–160. [doi:10.1145/383059.383071](https://doi.org/10.1145/383059.383071)

## A. Appendix – Deployment and Use

The archive contains the application, the corpus and the experiments. Install Docker Compose, Node.js, npm and Ollama. Start Ollama and open a Bash terminal in the directory containing `compose.yaml`.

### Starting the application

```bash
ollama pull qwen3-embedding:0.6b
ollama pull qwen3.5:2b
cd frontend
npm ci
VITE_DATA_MODE=api npm run build
cd ..
docker compose up -d --build
```

The setting `VITE_DATA_MODE=api` connects the interface to the servers. The default Ollama address is `http://host.docker.internal:11434`. On Linux, set `OLLAMA_URL` to an address accessible from the three containers before starting them.

On <http://127.0.0.1:4001>, click on *Documents* and select the file `03_teletravail.txt` in the `corpus/documents` directory. Ask “Combien de jours par semaine peut-on travailler à distance ?” and compare the reply with the passage displayed. Nodes B and C provide the same service on ports 4002 and 4003.

### Checking the implementation

```bash
docker compose exec -e WEB_PORT= -e KNOWLEDGE_DATA_DIR=/tmp/t node-a mix test
docker compose stop node-a
```

Ask again on port 4002 and check the warning. Run `docker compose start node-a` to restart A. The route `/api/health` reports the last local check. To stop the application while keeping the data, use `docker compose down`.

With Python 3.10 or later, the first two Python commands verify the saved results. The last two repeat the experiments in isolated containers.

```bash
cd experiments/distributed
python3 corpus.py
python3 cluster.py --read results
python3 cluster.py
python3 cluster.py --recovery-trials 3 --output repair.json
```

*OpenAI Codex assisted in revising the code, running tests, analysing the results and drafting this report.*

## B. Appendix – The Caveman Experiment

Since the same passage is stored on two nodes, we wanted to determine how much space we could save by shortening the documents before indexing them. We also wanted to know whether we would still obtain the same answers.

For this experiment, we imported the 24 files into two groups of three containers. In the first group we kept the original text. In the second, we asked *qwen3.5:2b* to rewrite each document in a more concise form, following an adaptation of the [Ultracave instructions](https://github.com/JuliusBrussee/caveman/blob/main/skills/ultracave/SKILL.md). We then divided the new text into passages and calculated their embeddings.

| **Variable**                                      | **Original text** | **Caveman** |
|:--------------------------------------------------|------------------:|------------:|
| Text, one copy per file (bytes)                   |            14,109 |      10,861 |
| Number of passages                                |                72 |          40 |
| Encoded versions, one copy per file (bytes)       |           934,048 |     531,096 |
| Total size of the three DETS files (bytes)        |         3,082,775 |   1,523,612 |
| All required titles among the first five passages |             25/25 |       24/25 |
| Answers accepted                                  |             21/29 |       12/29 |
| Median response time (seconds)                    |             2.048 |       2.238 |

*Table B1 – Storage, retrieval and answers before and after rewriting the documents*

The text was reduced by 23.0% and the encoded versions by 43.1%. Part of this difference can be explained by the reduction in the number of vectors from 72 to 40. The lengths of the DETS files also depend on the allocation of the records. The two groups had different version identifiers and consequently different distributions of the copies.

For nine questions we accepted both answers, for twelve only the original one and for three only the one obtained with Caveman. For the remaining five we accepted neither. For example, for four days of leave, the answer obtained with Caveman specified five days’ notice. The passage retrieved still mentioned the required three weeks. The error therefore cannot be attributed solely to the rewriting.

We asked each question once per condition on a computer equipped with an NVIDIA GeForce RTX 5070. We alternated the order and set the temperature to zero. This single comparison does not establish a general effect on response times. The archive contains the 58 answers and the corresponding assessments in `experiments/caveman/results`. The application delivered with the report retains the original texts.
