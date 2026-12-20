CREATE SCHEMA QLX AUTHORIZATION dbo;
GO
CREATE TABLE QLX.Family(FamilyCode nvarchar(20) PRIMARY KEY,FamilyName nvarchar(60) NOT NULL UNIQUE);
CREATE TABLE QLX.Item(ItemCode nvarchar(20) PRIMARY KEY,FamilyCode nvarchar(20) NOT NULL REFERENCES QLX.Family,ItemName nvarchar(60) NOT NULL UNIQUE);
CREATE TABLE QLX.Variant(VariantCode nvarchar(20) PRIMARY KEY,ItemCode nvarchar(20) NOT NULL REFERENCES QLX.Item,VariantName nvarchar(60) NOT NULL,Price decimal(12,2) NOT NULL CHECK(Price>0));
INSERT QLX.Family VALUES('Desk','Desk equipment'),('Mobile','Mobile devices'),('Other','Unavailable');
INSERT QLX.Item VALUES('Chair','Desk','Office chair'),('Stand','Desk','Monitor stand'),('Phone','Mobile','Work phone'),('Tablet','Mobile','Tablet computer');
INSERT QLX.Variant VALUES('Mesh','Chair','Mesh back',45.20),('Fixed','Stand','Fixed height',16.10),('Adjust','Stand','Adjustable height',39.95),
 ('Wifi','Tablet','Wi-Fi only',12.35),('LTE','Tablet','Mobile broadband',26.80),('Dual','Phone','Dual SIM',28.00);
CREATE TABLE QLX.Quote(QuoteId int IDENTITY PRIMARY KEY,OwnerFqn nvarchar(200) NOT NULL UNIQUE,
 Revision int NOT NULL,Total decimal(18,2) NOT NULL,Stage varchar(12) NOT NULL CHECK(Stage IN ('Draft','Submitted')),Justification nvarchar(200));
CREATE TABLE QLX.Line(QuoteId int NOT NULL REFERENCES QLX.Quote,VariantCode nvarchar(20) NOT NULL REFERENCES QLX.Variant,
 Units int NOT NULL CHECK(Units BETWEEN 1 AND 10000),Price decimal(12,2) NOT NULL CHECK(Price>0),
 DeliverySite nvarchar(80),DeliveryNote nvarchar(200),PRIMARY KEY(QuoteId,VariantCode));
CREATE TABLE QLX.Receipt(QuoteId int NOT NULL REFERENCES QLX.Quote,RequestId uniqueidentifier NOT NULL,
 Payload nvarchar(max) NOT NULL,Revision int NOT NULL,PRIMARY KEY(QuoteId,RequestId),UNIQUE(QuoteId,Revision));
GO
