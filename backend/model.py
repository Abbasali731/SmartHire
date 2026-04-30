from transformers import AutoTokenizer, AutoModelForSequenceClassification
import torch
import torch.nn.functional as F
import re

model_name = "distilbert-base-uncased-finetuned-sst-2-english"

tokenizer = AutoTokenizer.from_pretrained(model_name)
model = AutoModelForSequenceClassification.from_pretrained(model_name)
model.eval()

CLS_ID = tokenizer.cls_token_id
SEP_ID = tokenizer.sep_token_id


def analyze_sentiment(text: str):

    if len(text.split()) < 6:
        
        return 50.0

    token_ids = tokenizer.encode(text, add_special_tokens=False)

    CHUNK_SIZE = 400
    STEP = 350

    chunks = [token_ids[i:i+CHUNK_SIZE] for i in range(0, len(token_ids), STEP)]

    scores = []

    for chunk in chunks:
        input_ids = [CLS_ID] + chunk + [SEP_ID]
        input_tensor = torch.tensor([input_ids])
        mask = torch.ones_like(input_tensor)

        with torch.no_grad():
            logits = model(input_ids=input_tensor, attention_mask=mask).logits

        probs = F.softmax(logits, dim=1)[0]
        scores.append(probs[1].item())

    return (sum(scores) / len(scores)) * 100



def preprocess_text(text: str):

    text = text.lower()

    # remove noise (common in speech-to-text)
    text = re.sub(r'\[.*?\]', '', text)
    text = re.sub(r'[^a-z0-9.,!? ]+', '', text)

    # split into sentences
    sentences = re.split(r'[.!?]+', text)

    # remove very short sentences
    sentences = [s.strip() for s in sentences if len(s.split()) >= 4]

    return sentences


FILLERS = ["um", "uh", "like", "you know", "actually"]
WEAK = ["i think", "maybe", "i guess", "not sure", "probably"]


def count_patterns(text, patterns):
    return sum(text.count(p) for p in patterns)


def calculate_confidence(sentiment, fillers, weak, words):

    base = max(sentiment, 50)

    filler_penalty = min((fillers / max(words, 1)) * 300, 25)
    weak_penalty = min((weak / max(words, 1)) * 400, 30)

    return max(0, min(100, base - filler_penalty - weak_penalty))


def rating(score):
    if score >= 80:
        return "Excellent"
    elif score >= 60:
        return "Good"
    elif score >= 40:
        return "Fair"
    else:
        return "Needs Improvement"


def generate_summary(score, fillers, weak):

    if score >= 80:
        return "Highly confident and clear communication with minimal hesitation."

    elif score >= 60:
        return "Good communication overall, though some hesitation and filler usage is present."

    elif score >= 40:
        return "Moderate confidence with noticeable uncertainty and lack of clarity."

    else:
        return "Low confidence communication with frequent hesitation and unclear responses."



def analyze_interview_paragraph(paragraph: str):

    sentences = preprocess_text(paragraph)

    if not sentences:
        return {"error": "No valid content"}

    total_sentiment = 0
    total_words = 0
    total_fillers = 0
    total_weak = 0

    for sent in sentences:

        sentiment = analyze_sentiment(sent)

        words = len(sent.split())
        fillers = count_patterns(sent, FILLERS)
        weak = count_patterns(sent, WEAK)

        total_sentiment += sentiment
        total_words += words
        total_fillers += fillers
        total_weak += weak

    avg_sentiment = total_sentiment / len(sentences)

    confidence = calculate_confidence(
        avg_sentiment,
        total_fillers,
        total_weak,
        total_words
    )

    return {
        "score": round(confidence, 2),
        "rating": rating(confidence),
        "summary": generate_summary(confidence, total_fillers, total_weak),
        "stats": {
            "total_words": total_words,
            "filler_words": total_fillers,
            "weak_phrases": total_weak,
            "sentences_analyzed": len(sentences)
        }
    }