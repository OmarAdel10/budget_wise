"""Summarize the JSON written by the BudgetWise Android voice benchmark."""
import argparse
import json
import math
from pathlib import Path
import statistics


def summarize(rows, measure):
    totals = {key: 0 for key in ("reference", "substitutions", "insertions", "deletions")}
    for row in rows:
        for key in totals:
            totals[key] += row["scores"][measure][key]
    errors = sum(count for key, count in totals.items() if key != "reference")
    totals["rate"] = errors / totals["reference"] if totals["reference"] else None
    return totals


def timing(rows, key):
    values = sorted(row[key] for row in rows)
    if not values:
        return None
    return {
        "median": statistics.median(values),
        "p95": values[math.ceil(len(values) * 0.95) - 1],
        "min": values[0],
        "max": values[-1],
    }


def has_repeated_trigram(text):
    words = text.split()
    return any(
        words[i:i+3] == words[i+3:i+6] == words[i+6:i+9]
        for i in range(len(words) - 8)
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("report", type=Path)
    args = parser.parse_args()
    report = json.loads(args.report.read_text())
    all_rows = report["samples"]
    rows = [row for row in all_rows if "scores" in row]
    comparisons = [row["financialComparison"] for row in rows if "financialComparison" in row]
    financial = {
        metric: {
            "eligible": sum(c.get(metric) is not None for c in comparisons),
            "matched": sum(c.get(metric) is True for c in comparisons),
        }
        for metric in ("amounts_match", "currencies_match", "transaction_types_match")
    }
    summary = {
        **{key: report[key] for key in ("model", "revision", "runtime")},
        "samples": len(all_rows),
        "scored": len(rows),
        "errors": [{"id": row["id"], "error": row.get("error")} for row in all_rows if "scores" not in row],
        "empty": sum(row.get("empty", not row.get("text", "").strip()) for row in rows),
        "three_consecutive_trigrams": sum(row.get("repeatedTrigram", has_repeated_trigram(row.get("normalizedTranscript", ""))) for row in rows),
        "financial_parser_agreement": financial,
        "first_initialization_ms": rows[0]["initMs"] if rows else None,
        "inference_ms": timing(rows, "inferenceMs"),
        "bridge_wall_ms": timing(rows, "wallMs"),
        "wer_raw": summarize(rows, "rawWords"),
        "wer_normalized": summarize(rows, "normalizedWords"),
        "cer_raw": summarize(rows, "rawChars"),
        "cer_normalized": summarize(rows, "normalizedChars"),
    }
    print(json.dumps(summary, indent=2))


if __name__ == "__main__":
    main()
